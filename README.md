# LocalLLMBench — release binaries

Public download host for the **LocalLLMBench** client (`llmbench`). Source lives
in the private repo; prebuilt, checksummed binaries are published here as
GitHub Releases.

## Install

```sh
# macOS / Linux
curl -fsSL https://raw.githubusercontent.com/bmhaskar/localllmbench-dist/main/install.sh | sh
```

Or grab an archive for your platform from the [Releases](https://github.com/bmhaskar/localllmbench-dist/releases) page and verify its `.sha256`.

Assets are named `llmbench-<tag>-<target>.<ext>` for:
`aarch64-apple-darwin`, `x86_64-apple-darwin`, `x86_64-unknown-linux-musl`,
`aarch64-unknown-linux-musl`, `x86_64-pc-windows-msvc`.