# Contributing / 開発への参加

Use Issues for reproducible bugs and feature ideas. Translations, accessibility findings and hardware test reports are welcome. Remove identifying device names and account details. For security reports, see SECURITY.md.

Run `tests/run.sh` and `./build.command --no-open` on macOS with recent Apple Command Line Tools. Use a clean checkout so an existing app is never overwritten. The local build is ad hoc signed. Physical audio changes require a safe test session and restoration of both defaults. See TESTING.md.

Keep input and output independent. Do not add recording, telemetry, login items or network dependencies to the app. Keep both UI languages and docs in sync. Submit small pull requests explaining the user problem, changes and tests. Leave signed release files to the maintainer.

日本語のIssue・PRも歓迎します。機器名や個人情報は伏せてください。実機テストでは会議や録音を避け、設定を元に戻してください。
