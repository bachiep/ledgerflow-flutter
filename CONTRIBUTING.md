# Contributing

Thank you for contributing to **LedgerFlow**.

## Development Setup

```bash
# Prerequisites: Flutter 3.41+, Dart 3.11+, Android SDK (optional for APK builds)
git clone https://github.com/bachiep/ledgerflow-flutter.git
cd ledgerflow-flutter
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # required after Drift schema changes
flutter analyze --no-pub
flutter test --no-pub --concurrency=1 --timeout 30s
```

> On Windows, `flutter test` requires `sqlite3.dll` (x64) on `PATH` for Drift's in-memory `NativeDatabase`.

## Workflow

1. **Open an Issue** describing the bug or enhancement.
2. **Create a branch** from `main`: `feat/issue-<n>-<slug>` or `fix/issue-<n>-<slug>`.
3. **Add unit, Drift DB, BLoC, or widget tests** for new behavior.
4. **Follow Conventional Commits**: `feat(ledger): add multi-currency support (#5)`.
5. **Verify locally** before pushing: `flutter analyze --no-pub && flutter test --no-pub --concurrency=1 --timeout 30s`.
6. **Open a Pull Request** referencing the issue: `Closes #<n>`.

## Code Standards

- Flutter 3.41+ and Dart 3 null safety (`sealed class Result<T>` / `Failure`).
- Shared and domain state lives in `Bloc`/`Cubit` (`restartable()` for search debounce, `droppable()` for outbox sync); transient local form/modal UI controls use `StatefulWidget`.
- All domain writes and `sync_outbox` mutations must execute inside atomic Drift `transaction(...)` blocks.
- Keep offline-first Guest mode functional without requiring a Supabase backend.

## Web Demo

The WebAssembly SQLite demo (`sqlite3.wasm` + IndexedDB) deploys automatically to GitHub Pages on pushes to `main` via `.github/workflows/pages.yml`.
