# Issues

Every issue found while testing Fold, with its fix and the retest result.

| # | Round | Found | Issue | Fix | Retest |
|---|---|---|---|---|---|
| 1 | design | mockup render | Display text drew mirrored in the small mockup windows because the CoreText text matrix was not reset. | Set the text matrix to identity before each frame draw. | Mockups re-rendered and read correctly. |
| 2 | core | unit test | Hard-wrapped plain text joined only the first two lines of a paragraph. | Compare against the previous physical line, not the merged paragraph. | `testHardWrappedLinesAreRejoined` passes. |
