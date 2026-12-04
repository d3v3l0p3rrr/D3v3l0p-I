# Licenses

## RussianLocalizer

```
MIT License

Copyright (c) 2025 RussianLocalizer Contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## Dependencies

### swift-dependencies

**Repository:** https://github.com/pointfreeco/swift-dependencies  
**Version:** 1.4.0  
**License:** MIT

```
MIT License

Copyright (c) 2022 Point-Free, Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

**Purpose:** Dependency injection and testing architecture  
**Runtime Impact:** Compiled into app binary, no network, no data collection

---

### swift-custom-dump

**Repository:** https://github.com/pointfreeco/swift-custom-dump  
**Version:** 1.3.0  
**License:** MIT

```
MIT License

Copyright (c) 2022 Point-Free, Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

**Purpose:** Enhanced test output and diffing  
**Runtime Impact:** Compiled into test binary only, not in app release build

---

## System Frameworks (Apple)

These are part of iOS/macOS SDK, not bundled:

| Framework | Purpose | License |
|-----------|---------|---------|
| Foundation | Base types, networking, persistence | Apple SDK License |
| SwiftUI | Declarative UI | Apple SDK License |
| Combine | Reactive programming | Apple SDK License |
| Translation | On-device ML translation (iOS 17.4+) | Apple SDK License |
| Vision | On-device OCR | Apple SDK License |
| CoreGraphics | 2D drawing, geometry | Apple SDK License |
| CoreImage | Image processing | Apple SDK License |
| CoreMedia | Media pipeline, CMSampleBuffer | Apple SDK License |
| ReplayKit | Screen recording | Apple SDK License |
| ScreenCaptureKit | macOS screen capture | Apple SDK License |
| ApplicationServices | macOS Accessibility (AXUIElement) | Apple SDK License |
| os.log | Unified logging | Apple SDK License |

All Apple frameworks used via standard SDK linking. No private APIs.

---

## License Compliance Summary

| Component | License | SPDX | Distribution | Attribution Required |
|-----------|---------|------|--------------|---------------------|
| RussianLocalizer | MIT | MIT | App Binary | Yes (this file) |
| swift-dependencies | MIT | MIT | App Binary | Yes (this file) |
| swift-custom-dump | MIT | MIT | Test Binary Only | Yes (this file) |
| Apple SDK Frameworks | Apple SDK | LicenseRef-Apple | System | No (system) |

---

## App Store Compliance

All included licenses are:
- ✅ OSI-approved (MIT)
- ✅ Compatible with App Store
- ✅ No copyleft / viral clauses
- ✅ No attribution in UI required (MIT only requires reproduction in distribution)
- ✅ No runtime license checks needed

This `LICENSES.md` file is included in the app bundle via Settings.bundle for user access.

---

## Verification

To verify licenses match source:

```bash
# Check swift-dependencies
swift package show-dependencies --format json | jq '.dependencies[] | select(.url | contains("swift-dependencies"))'

# Check swift-custom-dump  
swift package show-dependencies --format json | jq '.dependencies[] | select(.url | contains("swift-custom-dump"))'

# View resolved versions
cat Package.resolved
```

All licenses current as of 2025-01-XX. Check repositories for updates.