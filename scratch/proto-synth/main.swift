// Window synth prototype: every window is a synth module, the geometry between them is the patch.
// Single file. Build:
//   mkdir -p build/mc && CLANG_MODULE_CACHE_PATH=$PWD/build/mc swiftc -O -swift-version 5 -module-cache-path build/mc main.swift -o WindowSynth.app/Contents/MacOS/WindowSynth

import Foundation
import AppKit
import AVFoundation
import Accelerate
import os

// MARK: - Pure mapping: Geometry -> Patch

enum ModuleID: String, CaseIterable, Codable, Hashable {
    case clock, voice, filter, echo
}

struct Rect: Codable, Equatable {
    var x: Double, y: Double, w: Double, h: Double   // top-left origin
    var cx: Double { x + w / 2 }
    var cy: Double { y + h / 2 }
    var area: Double { w * h }
}

struct Geometry {
    var frames: [ModuleID: Rect]
    var screenW: Double
    var screenH: Double
}

struct Patch: Codable, Equatable {
    var tempo: Double        // steps per minute
    var freq: Double         // Hz, quantised
    var wave: Double         // 0 = sine, 1 = saw
    var cutoff: Double       // Hz
    var resonance: Double    // Q
    var delayTime: Double    // seconds
    var delayMix: Double     // 0...1
    var voiceOn: Bool        // CLOCK patched to VOICE
    var echoOn: Bool
}

enum Tuning {
    static let patchDistance = 300.0
    static let echoDistance = 80.0
    static let minW = 150.0, maxW = 800.0
    static let minH = 150.0, maxH = 700.0
    static let scaleDegrees = [0, 3, 5, 7, 10]       // minor pentatonic
    static let baseMidi = 45                          // A2
    static let noteCount = 15                         // 3 octaves
}

@inline(__always) func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }

/// Edge-to-edge distance between two rects (0 when they touch or overlap).
func gap(_ a: Rect, _ b: Rect) -> Double {
    let dx = max(0, max(a.x - (b.x + b.w), b.x - (a.x + a.w)))
    let dy = max(0, max(a.y - (b.y + b.h), b.y - (a.y + a.h)))
    return hypot(dx, dy)
}

func overlapArea(_ a: Rect, _ b: Rect) -> Double {
    let ox = max(0, min(a.x + a.w, b.x + b.w) - max(a.x, b.x))
    let oy = max(0, min(a.y + a.h, b.y + b.h) - max(a.y, b.y))
    return ox * oy
}

func noteIndex(forCentreX cx: Double, screenW: Double) -> Int {
    let t = clamp01(cx / max(1, screenW))
    return min(Tuning.noteCount - 1, Int(t * Double(Tuning.noteCount)))
}

func midiNote(index: Int) -> Int {
    Tuning.baseMidi + 12 * (index / 5) + Tuning.scaleDegrees[index % 5]
}

func midiToHz(_ m: Int) -> Double { 440.0 * pow(2.0, Double(m - 69) / 12.0) }

func noteName(midi: Int) -> String {
    let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    return "\(names[midi % 12])\(midi / 12 - 1)"
}

/// Which modules each module is patched to (frame gap <= 300 pt).
func links(_ g: Geometry) -> [ModuleID: [ModuleID]] {
    var out: [ModuleID: [ModuleID]] = [:]
    for a in ModuleID.allCases {
        out[a] = ModuleID.allCases.filter { b in
            b != a && gap(g.frames[a]!, g.frames[b]!) <= Tuning.patchDistance
        }
    }
    return out
}

func mapGeometry(_ g: Geometry) -> Patch {
    let clock = g.frames[.clock]!, voice = g.frames[.voice]!
    let filter = g.frames[.filter]!, echo = g.frames[.echo]!

    // CLOCK: width -> tempo (narrow = fast), 240...60 steps/min
    let wc = clamp01((clock.w - Tuning.minW) / (Tuning.maxW - Tuning.minW))
    let tempo = 240 - wc * 180

    // VOICE: x-centre -> quantised pitch; height -> sine..saw
    let idx = noteIndex(forCentreX: voice.cx, screenW: g.screenW)
    let freq = midiToHz(midiNote(index: idx))
    let wave = clamp01((voice.h - Tuning.minH) / (Tuning.maxH - Tuning.minH))

    // FILTER: centre distance to VOICE -> cutoff (exp, 250...8000 Hz); overlap with VOICE -> Q
    let d = hypot(filter.cx - voice.cx, filter.cy - voice.cy)
    let n = clamp01(d / max(1, g.screenW))
    let cutoff = 250.0 * pow(8000.0 / 250.0, 1 - n)
    let ov = overlapArea(filter, voice) / max(1, min(filter.area, voice.area))
    let resonance = 0.707 + clamp01(ov) * 9.0

    // ECHO: active when within 80 pt of (or overlapping) any other module
    let others = [clock, voice, filter]
    let nearest = others.map { gap(echo, $0) }.min()!
    let echoOn = nearest <= Tuning.echoDistance
    let we = clamp01((echo.w - Tuning.minW) / (Tuning.maxW - Tuning.minW))
    let delayTime = 0.08 + we * 0.72
    let delayMix = echoOn ? 0.7 - 0.5 * clamp01(nearest / Tuning.echoDistance) : 0

    // VOICE is audible only when CLOCK is patched to it
    let voiceOn = gap(clock, voice) <= Tuning.patchDistance

    return Patch(tempo: tempo, freq: freq, wave: wave, cutoff: cutoff, resonance: resonance,
                 delayTime: delayTime, delayMix: delayMix, voiceOn: voiceOn, echoOn: echoOn)
}

// MARK: - DSP (hand written, reads only a Patch)

final class SynthDSP {
    let sr: Double
    private var phase = 0.0
    private var primed = false
    private var freqS = 110.0, waveS = 0.0, cutS = 1000.0, resS = 0.707, delayS = 0.3, mixS = 0.0
    private var env = 0.0
    private var attacking = false
    private var stepCounter = 0.0
    private var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0, z1 = 0.0, z2 = 0.0
    private var coefCounter = 0
    private let delayBuf: UnsafeMutablePointer<Float>
    private let delaySize: Int
    private var writeIdx = 0
    private let feedback = 0.4
    private let master = 0.2
    private let decayTau = 0.22
    private let attackTime = 0.003

    init(sampleRate: Double) {
        sr = sampleRate
        delaySize = Int(sampleRate * 1.0) + 8
        delayBuf = UnsafeMutablePointer<Float>.allocate(capacity: delaySize)
        delayBuf.initialize(repeating: 0, count: delaySize)
    }
    deinit { delayBuf.deallocate() }

    private func polyBLEP(_ t: Double, _ dt: Double) -> Double {
        if t < dt { let x = t / dt; return x + x - x * x - 1 }
        if t > 1 - dt { let x = (t - 1) / dt; return x * x + x + x + 1 }
        return 0
    }

    private func updateFilter() {
        let fc = min(max(cutS, 20), sr * 0.45)
        let q = max(0.5, resS)
        let w0 = 2 * Double.pi * fc / sr
        let c = cos(w0), alpha = sin(w0) / (2 * q)
        let a0 = 1 + alpha
        b0 = ((1 - c) / 2) / a0
        b1 = (1 - c) / a0
        b2 = b0
        a1 = (-2 * c) / a0
        a2 = (1 - alpha) / a0
    }

    func render(into out: UnsafeMutablePointer<Float>, frames: Int, patch p: Patch) {
        if !primed {
            freqS = p.freq; waveS = p.wave; cutS = p.cutoff; resS = p.resonance
            delayS = p.delayTime; mixS = p.delayMix
            primed = true
            updateFilter()
        }
        let kFast = 1 - exp(-1 / (sr * 0.02))
        let kSlow = 1 - exp(-1 / (sr * 0.05))
        let kDelay = 1 - exp(-1 / (sr * 0.25))
        let decayCoef = exp(-1 / (sr * decayTau))
        let attackInc = 1 / (attackTime * sr)
        let stepLen = sr * 60.0 / max(1, p.tempo)
        let delayMax = Double(delaySize - 4)

        for i in 0..<frames {
            freqS += (p.freq - freqS) * kFast
            waveS += (p.wave - waveS) * kFast
            cutS += (p.cutoff - cutS) * kSlow
            resS += (p.resonance - resS) * kSlow
            delayS += (p.delayTime - delayS) * kDelay
            mixS += (p.delayMix - mixS) * kSlow

            // clock: a step fires when the counter runs out; voice only plays if patched
            if stepCounter <= 0 {
                if p.voiceOn { attacking = true }
                stepCounter += stepLen
            }
            stepCounter -= 1

            // envelope
            if attacking {
                env += attackInc
                if env >= 1 { env = 1; attacking = false }
            } else {
                env *= decayCoef
                if env < 1e-6 { env = 0 }
            }

            // oscillator: sine/saw blend
            let dt = freqS / sr
            phase += dt
            if phase >= 1 { phase -= 1 }
            let sine = sin(2 * Double.pi * phase)
            let saw = 2 * phase - 1 - polyBLEP(phase, dt)
            var x = ((1 - waveS) * sine + waveS * saw * 0.8) * env

            // low-pass biquad (RBJ), coefficients refreshed every 16 samples
            if coefCounter == 0 { updateFilter() }
            coefCounter = (coefCounter + 1) & 15
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            if abs(z1) < 1e-18 { z1 = 0 }
            if abs(z2) < 1e-18 { z2 = 0 }
            x = y

            // delay line with linear interpolation
            let d = min(max(delayS * sr, 1), delayMax)
            var rp = Double(writeIdx) - d
            if rp < 0 { rp += Double(delaySize) }
            let i0 = Int(rp)
            let frac = rp - Double(i0)
            let i1 = (i0 + 1) % delaySize
            let wet = Double(delayBuf[i0]) * (1 - frac) + Double(delayBuf[i1]) * frac
            delayBuf[writeIdx] = Float(x + feedback * wet)
            writeIdx += 1
            if writeIdx >= delaySize { writeIdx = 0 }
            let mixed = x + mixS * wet

            out[i] = Float(master * tanh(mixed))
        }
    }
}

// MARK: - Headless mode

struct Report: Codable {
    var patch: Patch
    var patchedTo: [String: [String]]
    var seconds: Double
    var sampleRate: Double
    var rms: Double
    var peak: Double
    var fundamentalHzAutocorr: Double
    var dominantHzFFT: Double
    var highBandRatioAbove1k: Double
    var wav: String
}

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write(Data((msg + "\n").utf8))
    exit(2)
}

func parseGeometry(_ s: String, screen: String) -> Geometry {
    let sc = screen.lowercased().split(separator: "x").compactMap { Double($0) }
    guard sc.count == 2 else { fail("bad --screen, expected WxH") }
    var frames: [ModuleID: Rect] = [:]
    for part in s.split(separator: ";") {
        let kv = part.split(separator: ":", maxSplits: 1)
        guard kv.count == 2, let id = ModuleID(rawValue: kv[0].trimmingCharacters(in: .whitespaces).lowercased()) else {
            fail("bad geometry entry: \(part)")
        }
        let nums = kv[1].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard nums.count == 4 else { fail("expected x,y,w,h in: \(part)") }
        frames[id] = Rect(x: nums[0], y: nums[1], w: nums[2], h: nums[3])
    }
    for id in ModuleID.allCases where frames[id] == nil { fail("missing module \(id.rawValue)") }
    return Geometry(frames: frames, screenW: sc[0], screenH: sc[1])
}

func writeWav(path: String, samples: [Float], sampleRate: Int) {
    var d = Data()
    func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
    func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
    let dataBytes = UInt32(samples.count * 2)
    d.append(contentsOf: Array("RIFF".utf8)); u32(36 + dataBytes)
    d.append(contentsOf: Array("WAVE".utf8))
    d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1)
    u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
    d.append(contentsOf: Array("data".utf8)); u32(dataBytes)
    for s in samples {
        var v = Int16(max(-32768, min(32767, (Double(s) * 32767).rounded()))).littleEndian
        d.append(Data(bytes: &v, count: 2))
    }
    do { try d.write(to: URL(fileURLWithPath: path)) } catch { fail("cannot write \(path): \(error)") }
}

/// Returns (dominant FFT peak Hz, fraction of spectral energy above 1 kHz).
func spectrum(_ x: [Float], sr: Double) -> (Double, Double) {
    var n = 1
    while n * 2 <= x.count { n *= 2 }
    let log2n = vDSP_Length(log2(Double(n)))
    var win = [Float](repeating: 0, count: n)
    vDSP_hann_window(&win, vDSP_Length(n), Int32(vDSP_HANN_NORM))
    var xw = [Float](repeating: 0, count: n)
    vDSP_vmul(x, 1, win, 1, &xw, 1, vDSP_Length(n))
    var re = [Float](repeating: 0, count: n / 2)
    var im = [Float](repeating: 0, count: n / 2)
    guard let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return (0, 0) }
    defer { vDSP_destroy_fftsetup(setup) }
    re.withUnsafeMutableBufferPointer { rp in
        im.withUnsafeMutableBufferPointer { ip in
            var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
            xw.withUnsafeBufferPointer { xp in
                xp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: n / 2) {
                    vDSP_ctoz($0, 2, &split, 1, vDSP_Length(n / 2))
                }
            }
            vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
        }
    }
    let binHz = sr / Double(n)
    var total = 0.0, high = 0.0, best = 0.0, bestK = 0
    for k in 1..<(n / 2) {
        let p = Double(re[k]) * Double(re[k]) + Double(im[k]) * Double(im[k])
        total += p
        if Double(k) * binHz >= 1000 { high += p }
        if Double(k) * binHz >= 40 && p > best { best = p; bestK = k }
    }
    if total < 1e-9 { return (0, 0) }
    // parabolic interpolation on log power
    var kf = Double(bestK)
    if bestK > 1 && bestK < n / 2 - 1 {
        func lp(_ k: Int) -> Double { log(Double(re[k]) * Double(re[k]) + Double(im[k]) * Double(im[k]) + 1e-30) }
        let a = lp(bestK - 1), b = lp(bestK), c = lp(bestK + 1)
        let den = a - 2 * b + c
        if den != 0 { kf += 0.5 * (a - c) / den }
    }
    return (kf * binHz, high / total)
}

/// Fundamental via autocorrelation: smallest lag that is a local max within 90% of the global max.
func autocorrFundamental(_ x: [Float], sr: Double) -> Double {
    let len = min(x.count / 2, 96000)
    let minLag = Int(sr / 1500), maxLag = Int(sr / 60)
    guard len > maxLag else { return 0 }
    var r = [Double](repeating: 0, count: maxLag + 2)
    x.withUnsafeBufferPointer { p in
        for lag in minLag...(maxLag + 1) {
            var v: Float = 0
            vDSP_dotpr(p.baseAddress!, 1, p.baseAddress! + lag, 1, &v, vDSP_Length(len))
            r[lag] = Double(v)
        }
    }
    let mx = r.max() ?? 0
    if mx <= 1e-9 { return 0 }
    for lag in (minLag + 1)...maxLag where r[lag] >= 0.9 * mx && r[lag] >= r[lag - 1] && r[lag] >= r[lag + 1] {
        let a = r[lag - 1], b = r[lag], c = r[lag + 1]
        let den = a - 2 * b + c
        let off = den != 0 ? 0.5 * (a - c) / den : 0
        return sr / (Double(lag) + off)
    }
    return 0
}

func runHeadless(args: [String]) -> Never {
    func value(_ flag: String) -> String? {
        if let i = args.firstIndex(of: flag), i + 1 < args.count { return args[i + 1] }
        return nil
    }
    guard let out = value("--render") else { fail("missing --render path") }
    guard let geo = value("--geometry") else { fail("missing --geometry") }
    let g = parseGeometry(geo, screen: value("--screen") ?? "1800x1100")
    let seconds = Double(value("--seconds") ?? "4") ?? 4
    let sr = 48000.0
    let patch = mapGeometry(g)
    let dsp = SynthDSP(sampleRate: sr)
    let total = Int(seconds * sr)
    var samples = [Float](repeating: 0, count: total)
    var pos = 0
    let block = 512
    samples.withUnsafeMutableBufferPointer { buf in
        while pos < total {
            let n = min(block, total - pos)
            dsp.render(into: buf.baseAddress! + pos, frames: n, patch: patch)
            pos += n
        }
    }
    var sumSq = 0.0, peak = 0.0
    for s in samples { sumSq += Double(s) * Double(s); peak = max(peak, Double(abs(s))) }
    let rms = sqrt(sumSq / Double(max(1, total)))
    let (dom, hi) = spectrum(samples, sr: sr)
    let fund = autocorrFundamental(samples, sr: sr)
    writeWav(path: out, samples: samples, sampleRate: Int(sr))
    var pt: [String: [String]] = [:]
    for (k, v) in links(g) { pt[k.rawValue] = v.map { $0.rawValue } }
    let rep = Report(patch: patch, patchedTo: pt, seconds: seconds, sampleRate: sr, rms: rms, peak: peak,
                     fundamentalHzAutocorr: fund, dominantHzFFT: dom, highBandRatioAbove1k: hi, wav: out)
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    print(String(data: try! enc.encode(rep), encoding: .utf8)!)
    exit(0)
}

// MARK: - Live app

final class PatchBox {
    private let lock: UnsafeMutablePointer<os_unfair_lock>
    private var patch: Patch
    init(_ p: Patch) {
        patch = p
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
    }
    func set(_ p: Patch) { os_unfair_lock_lock(lock); patch = p; os_unfair_lock_unlock(lock) }
    /// Audio thread: never blocks; keeps the previous value when contended.
    func tryGet(into p: inout Patch) {
        if os_unfair_lock_trylock(lock) { p = patch; os_unfair_lock_unlock(lock) }
    }
}

final class ModuleWindow {
    let id: ModuleID
    let window: NSWindow
    let title: NSTextField
    let readout: NSTextField
    init(id: ModuleID, color: NSColor, frame: NSRect) {
        self.id = id
        window = NSWindow(contentRect: frame, styleMask: [.titled, .resizable, .closable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.title = id.rawValue.uppercased()
        window.isReleasedWhenClosed = false
        window.backgroundColor = color
        window.minSize = NSSize(width: 140, height: 120)
        title = NSTextField(labelWithString: id.rawValue.uppercased())
        title.font = .systemFont(ofSize: 30, weight: .heavy)
        title.textColor = .white
        readout = NSTextField(labelWithString: "")
        readout.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        readout.textColor = NSColor.white.withAlphaComponent(0.95)
        readout.maximumNumberOfLines = 0
        readout.lineBreakMode = .byWordWrapping
        let stack = NSStackView(views: [title, readout])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        let cv = window.contentView!
        cv.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: cv.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: cv.trailingAnchor, constant: -10),
            stack.topAnchor.constraint(equalTo: cv.topAnchor, constant: 8),
        ])
        readout.preferredMaxLayoutWidth = 110
    }
}

final class AppController: NSObject, NSApplicationDelegate {
    var modules: [ModuleID: ModuleWindow] = [:]
    var engine: AVAudioEngine?
    var dsp: SynthDSP?
    var patchBox = PatchBox(Patch(tempo: 120, freq: 110, wave: 0, cutoff: 1000, resonance: 0.707,
                                  delayTime: 0.3, delayMix: 0, voiceOn: false, echoOn: false))

    var screenFrame: NSRect { NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1800, height: 1100) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        let sf = screenFrame
        // initial layout in top-left coordinates
        let layout: [(ModuleID, NSColor, Rect)] = [
            (.clock, NSColor(calibratedRed: 0.86, green: 0.40, blue: 0.10, alpha: 1), Rect(x: 120, y: 140, w: 260, h: 200)),
            (.voice, NSColor(calibratedRed: 0.15, green: 0.35, blue: 0.80, alpha: 1), Rect(x: 480, y: 140, w: 260, h: 320)),
            (.filter, NSColor(calibratedRed: 0.12, green: 0.55, blue: 0.35, alpha: 1), Rect(x: 820, y: 140, w: 240, h: 240)),
            (.echo, NSColor(calibratedRed: 0.62, green: 0.20, blue: 0.60, alpha: 1), Rect(x: 480, y: 560, w: 260, h: 220)),
        ]
        for (id, color, r) in layout {
            let ns = NSRect(x: sf.minX + r.x, y: sf.minY + sf.height - r.y - r.h, width: r.w, height: r.h)
            let m = ModuleWindow(id: id, color: color, frame: ns)
            modules[id] = m
            for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification] {
                NotificationCenter.default.addObserver(forName: name, object: m.window, queue: .main) { [weak self] _ in
                    self?.refresh()
                }
            }
            m.window.makeKeyAndOrderFront(nil)
        }
        refresh()
        startAudio()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let sub = NSMenu()
        sub.addItem(withTitle: "Quit WindowSynth", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = sub
        NSApp.mainMenu = main
    }

    func currentGeometry() -> Geometry {
        let sf = screenFrame
        var frames: [ModuleID: Rect] = [:]
        for (id, m) in modules {
            let f = m.window.frame
            frames[id] = Rect(x: f.minX - sf.minX, y: sf.minY + sf.height - f.maxY, w: f.width, h: f.height)
        }
        return Geometry(frames: frames, screenW: sf.width, screenH: sf.height)
    }

    func refresh() {
        guard modules.count == ModuleID.allCases.count else { return }
        let g = currentGeometry()
        let p = mapGeometry(g)
        patchBox.set(p)
        let lk = links(g)
        func patched(_ id: ModuleID) -> String {
            let l = lk[id] ?? []
            return "patched to: " + (l.isEmpty ? "-" : l.map { $0.rawValue }.joined(separator: ", "))
        }
        let idx = noteIndex(forCentreX: g.frames[.voice]!.cx, screenW: g.screenW)
        let note = noteName(midi: midiNote(index: idx))
        let f = g.frames
        modules[.clock]!.readout.stringValue =
            "width \(Int(f[.clock]!.w))\ntempo \(Int(p.tempo)) /min\n\(patched(.clock))"
        modules[.voice]!.readout.stringValue =
            "x-centre \(Int(f[.voice]!.cx))\nfreq \(String(format: "%.1f", p.freq)) Hz (\(note))\nheight \(Int(f[.voice]!.h))\nwave \(String(format: "%.2f", p.wave)) (0 sine, 1 saw)\n\(p.voiceOn ? "AUDIBLE" : "silent (no clock)")\n\(patched(.voice))"
        modules[.filter]!.readout.stringValue =
            "cutoff \(Int(p.cutoff)) Hz\nQ \(String(format: "%.2f", p.resonance))\n\(patched(.filter))"
        modules[.echo]!.readout.stringValue =
            "\(p.echoOn ? "ACTIVE" : "inactive (>80pt)")\ndelay \(Int(p.delayTime * 1000)) ms\nmix \(String(format: "%.2f", p.delayMix))\n\(patched(.echo))"
        for m in modules.values { m.readout.preferredMaxLayoutWidth = max(60, m.window.frame.width - 24) }
    }

    func startAudio() {
        let engine = AVAudioEngine()
        let sr = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let rate = sr > 0 ? sr : 48000
        let dsp = SynthDSP(sampleRate: rate)
        let box = patchBox
        var local = Patch(tempo: 120, freq: 110, wave: 0, cutoff: 1000, resonance: 0.707,
                          delayTime: 0.3, delayMix: 0, voiceOn: false, echoOn: false)
        let fmt = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let src = AVAudioSourceNode(format: fmt) { _, _, frameCount, abl -> OSStatus in
            box.tryGet(into: &local)
            let list = UnsafeMutableAudioBufferListPointer(abl)
            guard let first = list.first, let data = first.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            dsp.render(into: data, frames: Int(frameCount), patch: local)
            for b in list.dropFirst() {
                if let d = b.mData { memcpy(d, data, Int(frameCount) * MemoryLayout<Float>.size) }
            }
            return noErr
        }
        engine.attach(src)
        engine.connect(src, to: engine.mainMixerNode, format: fmt)
        do { try engine.start() } catch { NSLog("audio engine failed to start: \(error)") }
        self.engine = engine
        self.dsp = dsp
    }
}

// MARK: - Entry

let cliArgs = Array(CommandLine.arguments.dropFirst())
if cliArgs.contains("--render") {
    runHeadless(args: cliArgs)   // never creates NSApplication
}

let app = NSApplication.shared
let controller = AppController()
app.delegate = controller
app.setActivationPolicy(.regular)
app.run()
