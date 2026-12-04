# Contributing to RussianLocalizer

Thank you for contributing! This project values privacy, performance, and simplicity.

## Code of Conduct

- Be respectful and inclusive
- Prioritize user privacy in all changes
- Keep dependencies minimal
- Write clear, documented code

## Getting Started

### Prerequisites

- Xcode 16.0+
- iOS 18.0+ deployment target
- Swift 6.0+
- Apple Developer Account (for device testing with extensions)

### Setup

```bash
# Clone
git clone https://github.com/russianlocalizer/RussianLocalizer.git
cd RussianLocalizer

# Open in Xcode
open RussianLocalizer.xcodeproj

# Or build with SPM
swift build -c release
```

### Running Tests

```bash
# Xcode
xcodebuild test -scheme RussianLocalizer -destination 'platform=iOS Simulator,name=iPhone 16'

# SPM
swift test
```

## Development Workflow

### Branch Strategy

- `main` — production ready, tagged releases
- `develop` — integration branch (if needed)
- `feature/*` — new features
- `fix/*` — bug fixes
- `docs/*` — documentation only

### Commit Convention

```
type(scope): description

[optional body]

[optional footer]
```

Types: `feat`, `fix`, `docs`, `refactor`, `perf`, `test`, `chore`, `build`

Examples:
```
feat(extractor): add clipboard monitoring bridge
fix(translator): handle model download cancellation
docs(readme): update setup instructions
refactor(orchestrator): simplify pipeline
```

### Pull Request Process

1. Fork and create feature branch
2. Make changes with tests
3. Ensure SwiftLint passes (if configured)
4. Update documentation if API changes
5. Submit PR with description
6. Address review feedback
7. Squash merge to main

## Code Standards

### Swift Style

- Follow [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/)
- Use `public` for module API, `internal` default
- Prefer `struct` over `class` for value types
- Use `@unchecked Sendable` only with justification comment
- Document all public APIs with DocC comments

### Architecture Rules

- **Dependency Inversion**: Core protocols in `Protocols/`, implementations in `Services/`
- **Single Responsibility**: One type, one job
- **Testability**: Inject dependencies via `Dependencies` macro
- **Privacy First**: No network, no analytics, no persistent screen data

### Testing

- Unit test all public protocols and pure logic
- Integration test orchestrator pipeline
- Mock extractors/translator for UI tests
- Target: >80% coverage for Core module

```swift
// Example test pattern
@Dependency(\.translator) var translator

func testTranslateBatch() async throws {
    let texts = ["Hello", "World"]
    let results = try await translator.translateBatch(texts, from: "en", to: "ru")
    XCTAssertEqual(results.count, 2)
}
```

## Adding Features

### New Language Support

1. Add to `LocalizerConfiguration.TargetLanguage` enum
2. Verify Apple Translation Framework support
3. Add locale-appropriate test strings
4. Update `getRecognitionLanguages` in VisionOCRExtractor

### New Overlay Style

1. Add case to `LocalizerConfiguration.OverlayStyle`
2. Implement view in `OverlayController.swift`
3. Add display name and icon
4. Test all device sizes

### New Extractor

1. Implement `TextExtractor` protocol
2. Add to `LocalizerOrchestratorImpl` initialization
3. Handle permissions in `PermissionManagerImpl`
4. Add configuration options if needed

## Performance Guidelines

- Profile with Instruments (Time Profiler, Memory)
- Keep scan loops < 16ms per frame
- Batch translations (min 5, max 50 strings)
- Cache TranslationSessions per language pair
- Release CGImages/CMSampleBuffers immediately

## Privacy Checklist

Before submitting PR, verify:

- [ ] No network requests added
- [ ] No analytics/tracking code
- [ ] No persistent storage of screen content
- [ ] No third-party SDKs added
- [ ] User data stays on device
- [ ] Permissions clearly explained

## Documentation

- Update `README.md` for user-facing changes
- Update `ARCHITECTURE.md` for structural changes
- Add DocC comments for new public APIs
- Update `CHANGELOG.md` with version entry

## Release Process

1. Update version in `Package.swift` and `Info.plist`
2. Update `CHANGELOG.md`
3. Create git tag: `git tag -a 1.x.0 -m "Release 1.x.0"`
4. Push tag: `git push origin 1.x.0`
5. GitHub Actions builds and creates release
6. Submit to App Store Connect (manual)

## Questions?

Open an issue for:
- Bug reports (use template)
- Feature requests
- Architecture discussions
- Privacy concerns

## License

By contributing, you agree your contributions will be licensed under the MIT License.