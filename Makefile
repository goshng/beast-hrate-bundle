SHELL := /bin/bash
ROOT_DIR := $(CURDIR)

# Point to whichever file you manually downloaded:
# - Release tarball: beast-hrate-bench-linux-x86_64-ubuntu22.tar.gz
# - Actions zip:     beast-hrate-bench-linux-x64-ubuntu22.zip
TARBALL_ARCHIVE := $(ROOT_DIR)/beast-hrate-bench-linux-x86_64-ubuntu22.tar.gz
ZIP_ARCHIVE     := $(ROOT_DIR)/beast-hrate-bench-linux-x64-ubuntu22.zip
ARCHIVE         ?= $(if $(wildcard $(TARBALL_ARCHIVE)),$(TARBALL_ARCHIVE),$(ZIP_ARCHIVE))
CHECKSUMS ?= $(ROOT_DIR)/SHA256SUMS.txt

override OPENBLAS := $(ROOT_DIR)/openblas/lib/libopenblas.a
WORK ?= $(ROOT_DIR)/work
XML ?= $(ROOT_DIR)/xml
LOG_DIR := $(WORK)/logs

VENV_PYTHON ?= $(ROOT_DIR)/venv/bin/python
PYTHON ?= $(if $(wildcard $(VENV_PYTHON)),$(VENV_PYTHON),python3)

TARGET ?= beast
SITES ?= 1k
ARGS ?= --no-wait

export OPENBLAS
export WORK

.PHONY: help verify unpack check env beast beast-smoke hratebench compare bg logs status stop clean distclean

help:
	@echo "Targets:"
	@echo "  verify       Verify ARCHIVE against CHECKSUMS (if present)"
	@echo "  unpack       Extract .zip (and nested .tar.gz) or .tar.gz into ROOT_DIR"
	@echo "  check        Verify OPENBLAS, WORK, scripts, and bench.sh"
	@echo "  env          Create/sync uv environment if pyproject.toml exists"
	@echo "  beast-smoke  Run fast 1k BEAST smoke subset"
	@echo "  beast        Run BEAST benchmark (SITES=1k ARGS=...)"
	@echo "  hratebench   Run hratebench (SITES=1k ARGS=...)"
	@echo "  compare      Compare benchmark outputs"
	@echo "  bg           Run TARGET detached via bench.sh + PID file"
	@echo "  logs         Print latest log path for TARGET"
	@echo "  status       Check PID status for TARGET"
	@echo "  stop         Stop background PID for TARGET"
	@echo "  clean        Remove unpacked bundle files and logs"
	@echo "  distclean    clean + remove venv/.venv"

verify:
	@test -f "$(ARCHIVE)" || { echo "Missing ARCHIVE: $(ARCHIVE)" >&2; exit 1; }
	@if [ -f "$(CHECKSUMS)" ]; then \
		NAME=$$(basename "$(ARCHIVE)"); \
		grep -E "[[:space:]]\*?$${NAME}$$" "$(CHECKSUMS)" | sha256sum -c -; \
	else \
		echo "No $(CHECKSUMS) found; skipping checksum check"; \
	fi

unpack: verify
	@case "$(ARCHIVE)" in \
		*.zip) \
			command -v unzip >/dev/null 2>&1 || { echo "unzip is required" >&2; exit 1; } ;; \
		*.tar.gz|*.tgz) \
			command -v tar >/dev/null 2>&1 || { echo "tar is required" >&2; exit 1; } ;; \
		*) \
			echo "Unsupported archive format: $(ARCHIVE)" >&2; exit 1 ;; \
	esac
	@case "$(ARCHIVE)" in \
		*.zip) \
			unzip -qo "$(ARCHIVE)" -d "$(ROOT_DIR)"; \
			for t in "$(ROOT_DIR)"/beast-hrate-bench-linux-x86_64-*.tar.gz; do \
				if [ -f "$$t" ]; then \
					echo "Extracting $$t"; \
					tar -xzf "$$t" -C "$(ROOT_DIR)"; \
				fi; \
			done ;; \
		*.tar.gz|*.tgz) \
			tar -xzf "$(ARCHIVE)" -C "$(ROOT_DIR)" ;; \
	esac
	@test -f "$(OPENBLAS)" || { echo "Missing OPENBLAS after unpack: $(OPENBLAS)" >&2; exit 1; }
	@test -d "$(WORK)" || { echo "Missing WORK after unpack: $(WORK)" >&2; exit 1; }
	@echo "Unpacked $(ARCHIVE) into $(ROOT_DIR)"

env:
	@if [ -f "$(ROOT_DIR)/pyproject.toml" ] && command -v uv >/dev/null 2>&1; then \
		uv sync; \
	else \
		echo "Skipping uv sync (no pyproject.toml or uv not installed)"; \
	fi

check:
	@test -f "$(OPENBLAS)" || { echo "Missing OPENBLAS: $(OPENBLAS)" >&2; exit 1; }
	@test -d "$(WORK)" || { echo "Missing WORK: $(WORK)" >&2; exit 1; }
	@test -d "$(XML)" || { echo "Missing xml: $(XML): copy from 12222026.zip" >&2; exit 1; }
	@test -f "$(ROOT_DIR)/scripts/run_beast.py" || { echo "Missing scripts/run_beast.py: copy from 12222026.zip" >&2; exit 1; }
	@test -f "$(ROOT_DIR)/scripts/run_hratebench.py" || { echo "Missing scripts/run_hratebench.py" >&2; exit 1; }
	@test -x "$(ROOT_DIR)/bench.sh" || { echo "Missing or non-executable bench.sh" >&2; exit 1; }
	@echo "OPENBLAS=$(OPENBLAS)"
	@echo "WORK=$(WORK)"
	@echo "PYTHON=$(PYTHON)"

beast-smoke: check
	$(PYTHON) "$(ROOT_DIR)/scripts/run_beast.py" --sites 1k --only S4-bal-N8-b0.01 --no-wait $(ARGS)

beast: check
	$(PYTHON) "$(ROOT_DIR)/scripts/run_beast.py" --sites $(SITES) $(ARGS)

hratebench: check
	$(PYTHON) "$(ROOT_DIR)/scripts/run_hratebench.py" --sites $(SITES) $(ARGS)

compare: check
	$(PYTHON) "$(ROOT_DIR)/scripts/compare.py" $(ARGS)

fg: check
	@mkdir -p "$(LOG_DIR)"
	WORK="$(WORK)" "$(ROOT_DIR)/bench.sh" "$(TARGET)" --sites "$(SITES)" $(ARGS)

bg: check
	@mkdir -p "$(LOG_DIR)"
	@BEFORE=$$(ls -1t "$(LOG_DIR)/$(TARGET)-"*.log 2>/dev/null | head -n 1 || true); \
	nohup "$(ROOT_DIR)/bench.sh" "$(TARGET)" --sites "$(SITES)" $(ARGS) </dev/null >/dev/null 2>&1 & \
	PID=$$!; \
	echo "$$PID" > "$(LOG_DIR)/$(TARGET).pid"; \
	for _ in $$(seq 1 30); do \
		LATEST=$$(ls -1t "$(LOG_DIR)/$(TARGET)-"*.log 2>/dev/null | head -n 1 || true); \
		if [ -n "$$LATEST" ] && [ "$$LATEST" != "$$BEFORE" ]; then break; fi; \
		sleep 0.1; \
	done; \
	echo "Started $(TARGET) in background (PID=$$PID)"; \
	echo "Latest log: $${LATEST:-$(LOG_DIR)}"

logs:
	@LATEST=$$(ls -1t "$(LOG_DIR)/$(TARGET)-"*.log 2>/dev/null | head -n 1 || true); \
	if [ -z "$$LATEST" ]; then echo "No logs found in $(LOG_DIR)" >&2; exit 1; fi; \
	echo "$$LATEST"

status:
	@PID_FILE="$(LOG_DIR)/$(TARGET).pid"; \
	if [ ! -f "$$PID_FILE" ]; then echo "$(TARGET): no PID file"; exit 1; fi; \
	PID=$$(cat "$$PID_FILE"); \
	if kill -0 "$$PID" 2>/dev/null; then echo "$(TARGET): running (PID=$$PID)"; else echo "$(TARGET): stopped (stale PID=$$PID)"; fi

stop:
	@PID_FILE="$(LOG_DIR)/$(TARGET).pid"; \
	if [ ! -f "$$PID_FILE" ]; then echo "$(TARGET): no PID file"; exit 0; fi; \
	PID=$$(cat "$$PID_FILE"); \
	if kill -0 "$$PID" 2>/dev/null; then kill "$$PID" && echo "Sent SIGTERM to PID=$$PID"; else echo "Process $$PID not running"; fi; \
	rm -f "$$PID_FILE"

clean:
	@rm -rf "$(ROOT_DIR)/openblas" "$(ROOT_DIR)/work" "$(ROOT_DIR)/bin" "$(ROOT_DIR)/BUILD_INFO.txt"
	@rm -f "$(ROOT_DIR)"/beast-hrate-bench-linux-x86_64-*.tar.gz
	@echo "Cleaned unpacked bundle artifacts"

distclean: clean
	@rm -rf "$(ROOT_DIR)/venv" "$(ROOT_DIR)/.venv"
	@echo "Removed virtualenvs"
