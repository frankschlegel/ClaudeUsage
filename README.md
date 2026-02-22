# ClaudeUsage

`ClaudeUsage` provides:

- A Swift library for fetching Claude OAuth usage data from Anthropic and decoding it into typed Swift models.
- A CLI (`claude-usage`) for status-line friendly usage output (percent/text/unicode bars/json).

## Requirements

- macOS 13 or newer
- Swift 6 toolchain (SwiftPM)
- Xcode Command Line Tools installed (`xcode-select --install`)

## Install (CLI)

This is the recommended path if you want to use `claude-usage` in a shell prompt/status line.

### Build a release binary

```bash
git clone <repo-url>
cd AIUsage
swift build -c release
```

### Install to a user-local `PATH`

```bash
mkdir -p ~/.local/bin
cp .build/release/claude-usage ~/.local/bin/
```

If `~/.local/bin` is not already in your `PATH`, add this to your shell config (`~/.zshrc`):

```bash
export PATH="$HOME/.local/bin:$PATH"
```

Then restart your shell and verify:

```bash
claude-usage --help
```

### Makefile shortcuts (optional)

This repository includes a `Makefile` with local-install helpers:

```bash
make build
make install
make test
```

By default `make install` installs into `~/.local/bin`. Override with:

```bash
make install BINDIR=/some/other/bin
```

## Upgrade (CLI)

```bash
git pull
swift build -c release
cp .build/release/claude-usage ~/.local/bin/
```

Or with the included `Makefile`:

```bash
make install
```

## Quick Start

### Default compact output (status-line friendly)

```bash
claude-usage
```

Default behavior:

- Shows `five-hour` and `seven-day`
- Outputs remaining percentage (`100 - utilization`)
- Uses compact labels (`5h`, `7d`)
- Uses ANSI color by default for text/bar output

### Machine-readable percent output

```bash
claude-usage --format percent --window five-hour --window seven-day --no-color
```

Example shape:

```text
five-hour=75 seven-day=89
```

### Unicode bar output

```bash
claude-usage --format bar --bar-width 10
```

### JSON output (derived summary)

```bash
claude-usage --format json --window five-hour --window seven-day
```

Example output shape:

```json
{
  "thresholds": {
    "critical": 5,
    "warning": 20
  },
  "windows": [
    {
      "available": true,
      "id": "five-hour",
      "label": "5h",
      "remainingPercent": 75,
      "resetsAt": "2026-02-17T00:00:00Z",
      "status": "normal",
      "usedPercent": 25,
      "utilizationPercent": 25
    },
    {
      "available": true,
      "id": "seven-day",
      "label": "7d",
      "remainingPercent": 89,
      "resetsAt": "2026-02-19T05:59:59Z",
      "status": "normal",
      "usedPercent": 11,
      "utilizationPercent": 11
    }
  ]
}
```

JSON field notes:

- `thresholds.warning` / `thresholds.critical`: effective thresholds used for status classification (after CLI option parsing).
- `windows`: array in the same order as selected `--window` flags (or default order if omitted).
- `windows[].id`: canonical window identifier (`five-hour`, `seven-day`, etc.).
- `windows[].label`: compact label used by text/bar output (for example `5h`, `7d`).
- `windows[].available`: `false` when the selected window is missing/null in the backend payload.
- `windows[].utilizationPercent`: backend utilization rounded to a whole percent (nullable when unavailable).
- `windows[].usedPercent`: same current usage percentage as an integration-friendly derived field (nullable when unavailable).
- `windows[].remainingPercent`: `100 - utilizationPercent`, rounded and clamped, nullable when unavailable.
- `windows[].status`: one of `normal`, `warning`, `critical`, `unavailable`.
- `windows[].resetsAt`: reset timestamp as ISO8601 UTC string, or `null` if not available.

## CLI Options (Common)

- `--format text|percent|bar|json`
- `--window <value>` (repeatable)
- `--layout conjoined|separate`
- `--no-color`
- `--warning-threshold <double>` (default `20`)
- `--critical-threshold <double>` (default `5`)
- `--bar-width <int>` (default `10`)
- `--show-reset`

Supported `--window` values:

- `five-hour`
- `seven-day`
- `seven-day-cowork`
- `seven-day-sonnet`
- `seven-day-oauth-apps`
- `seven-day-opus`

## Status Line Integration Notes

Best practices for status-line usage:

- Use the built release binary, not `swift run`, to avoid startup/rebuild overhead.
- Prefer `--format percent` or `--format json` for scripting.
- Use `--no-color` unless your status line explicitly supports ANSI escape sequences.
- Keep selected windows explicit in scripts to avoid future ambiguity.

Example:

```bash
claude-usage --format percent --window five-hour --window seven-day --no-color
```

### Example: Python status line integration (JSON mode)

If your status line already handles formatting, colors, and custom bars, use `--format json` and render locally.

Command invocation:

```python
result = subprocess.run(
    [os.path.expanduser("~/.local/bin/claude-usage"), "--format", "json"],
    capture_output=True, text=True, timeout=3
)
data = json.loads(result.stdout)
```

Why this approach works well:

- The CLI handles token discovery and API retrieval.
- Your status line stays in control of presentation (colors, bar style, reset text).
- JSON output includes derived fields such as `usedPercent`, `remainingPercent`, `status`, labels, and thresholds.

This is generally the best choice for prompt/status integrations that already have custom rendering logic.

## Keychain Access Notes (macOS)

The default token discovery path includes keychain lookup.

This package defaults to a subprocess-first keychain backend (`/usr/bin/security`) with `Security.framework` fallback:

- This often reduces keychain permission prompts for the CLI in common macOS setups.
- It is not a security bypass; it changes which process requests access.
- If keychain lookup still prompts or fails, other token sources (environment/config files) may still satisfy the request.

## Install as a Swift Package Dependency (Library)

Add the package to your `Package.swift`:

```swift
.package(url: "<repo-url>", from: "0.1.0")
```

Depend on the library product:

```swift
.product(name: "ClaudeUsage", package: "ClaudeUsage")
```

Then:

```swift
import ClaudeUsage
```

Example:

```swift
import ClaudeUsage

let client = ClaudeUsageClient()
let usage = try await client.fetchUsage()
print(usage)
```

## Development

Build:

```bash
swift build
```

Run tests:

```bash
swift test
```

## Troubleshooting

### `claude-usage: command not found`

- Confirm the binary was copied to `~/.local/bin`
- Confirm `~/.local/bin` is in `PATH`
- Restart the shell after updating your shell config

### No usage/token found

The CLI checks token sources in this order:

1. `CLAUDE_CODE_OAUTH_TOKEN`
2. `CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR`
3. `.claude.json`
4. `.credentials.json`
5. macOS Keychain

### Keychain prompt appears

This can still happen depending on local keychain item ACLs. The subprocess-first backend reduces prompts in many setups but does not guarantee prompt-free access.
