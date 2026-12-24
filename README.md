# beast-hrate-bundle

An installation packaging for beagle-lib@hrate and beast-mcmc@hmc-clock that Xiang Ji made.

````markdown
## Quickstart (Manual Download)

1. Download the release tarball for your OS (`ubuntu22` or `ubuntu24`) and `SHA256SUMS.txt` from the GitHub Releases page into an empty folder, then place the `Makefile` next to them:

   ```bash
   mkdir -p beast-bench && cd beast-bench
   # Download beast-hrate-bench-linux-x86_64-ubuntu22.tar.gz (or ubuntu24) and SHA256SUMS.txt
   ```
````

2. Verify, unpack, sync Python dependencies (if `uv` is installed), and check paths:

```bash
make unpack env check

```

If you downloaded a GitHub Actions `.zip` instead of a release tarball:

```bash
make unpack ARCHIVE=beast-hrate-bench-linux-x64-ubuntu22.zip check

```

3. Run the smoke test:

```bash
make beast-smoke

```

4. Run a larger benchmark in the background and monitor it:

```bash
make bg TARGET=beast SITES=100k ARGS="--methods H HA"
make status TARGET=beast
tail -f "$(make -s logs TARGET=beast)"

```

5. Compare results or clean up:

```bash
make compare
make stop TARGET=beast   # if still running
make clean              # keep downloaded archive; use distclean to remove venvs too

```

### Troubleshooting

- **Stale `OPENBLAS` path:** The `Makefile` overrides `OPENBLAS` to `$(ROOT_DIR)/openblas/lib/libopenblas.a`, so external shell exports should not break `make check`. If a wrapper script still complains, run `unset OPENBLAS`.
- **Missing `uv`:** `make env` skips safely and falls back to `venv/bin/python` or `python3`.

```

<FollowUp label="Want a minimal one-line issue template for testers to report benchmark failures?" query="Draft a short GitHub issue template for external testers reporting beast-smoke or make check failures."/>

```
