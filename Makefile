SHELL := /bin/bash
ROOT_DIR := $(CURDIR)

ZIP_ARCHIVE ?= $(ROOT_DIR)/beast-hrate-bench-linux-x64-ubuntu22.zip
OPENBLAS ?= $(ROOT_DIR)/openblas/lib/libopenblas.a
WORK ?= $(ROOT_DIR)/work
LOG_DIR := $(WORK)/logs

VENV_PYTHON ?= $(ROOT_DIR)/venv/bin/python
PYTHON ?= $(if $(wildcard $(VENV_PYTHON)),$(VENV_PYTHON),python3)

TARGET ?= beast
SITES ?= 1k
ARGS ?=

export OPENBLAS
export WORK

.PHONY: check unpack beast hratebench compare bg logs clean distclean

REPO ?= $(shell git remote get-url origin 2>/dev/null | sed -E 's#(git@github\.com:|https://github\.com/)##; s/\.git$$//')
ARTIFACT_NAME ?= beast-hrate-bench-linux-x64-ubuntu22
RUN_ID ?=

.PHONY: fetch fetch-and-unpack

.PHONY: install-gh

install-gh:
	@if command -v gh >/dev/null 2>&1; then \
		echo "gh is already installed: $$(gh --version | head -n 1)"; \
		exit 0; \
	fi
	@SUDO=""; \
	if [ "$$(id -u)" -ne 0 ]; then \
		command -v sudo >/dev/null 2>&1 || { echo "Need root or sudo to install gh" >&2; exit 1; }; \
		SUDO="sudo"; \
	fi; \
	$$SUDO apt-get update && \
	$$SUDO apt-get install -y --no-install-recommends curl ca-certificates gnupg && \
	$$SUDO mkdir -p -m 755 /etc/apt/keyrings && \
	curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | $$SUDO tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null && \
	$$SUDO chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg && \
	echo "deb [arch=$$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages/github-cli stable main" | $$SUDO tee /etc/apt/sources.list.d/github-cli.list >/dev/null && \
	$$SUDO apt-get update && \
	$$SUDO apt-get install -y --no-install-recommends gh && \
	gh --version | head -n 1

fetch:
	@command -v gh >/dev/null 2>&1 || { echo "gh CLI is required (https://cli.github.com/)" >&2; exit 1; }
	@test -n "$(REPO)" || { echo "Set REPO=owner/repo (could not infer from git origin)" >&2; exit 1; }
	@if [ -n "$(RUN_ID)" ]; then \
		gh run download "$(RUN_ID)" -R "$(REPO)" -n "$(ARTIFACT_NAME)" -D "$(ROOT_DIR)"; \
	else \
		gh run download -R "$(REPO)" -n "$(ARTIFACT_NAME)" -D "$(ROOT_DIR)"; \
	fi
	@echo "Downloaded artifact '$(ARTIFACT_NAME)' from $(REPO) into $(ROOT_DIR)"

fetch-and-unpack: fetch unpack

unpack:
	@test -f "$(ZIP_ARCHIVE)" || { echo "Missing zip archive: $(ZIP_ARCHIVE)" >&2; exit 1; }
	@command -v unzip >/dev/null 2>&1 || { echo "unzip is required" >&2; exit 1; }
	@unzip -qo "$(ZIP_ARCHIVE)" -d "$(ROOT_DIR)"
	@for t in "$(ROOT_DIR)"/beast-hrate-bench-linux-x86_64-*.tar.gz; do \
		if [ -f "$$t" ]; then \
			echo "Extracting $$t"; \
			tar -xzf "$$t" -C "$(ROOT_DIR)"; \
		fi; \
	done
	@test -f "$(OPENBLAS)" || { echo "Missing OPENBLAS after unpack: $(OPENBLAS)" >&2; exit 1; }
	@test -d "$(WORK)" || { echo "Missing WORK after unpack: $(WORK)" >&2; exit 1; }
	@echo "Unpacked $(ZIP_ARCHIVE) into $(ROOT_DIR)"

check:
	@test -f "$(OPENBLAS)" || { echo "Missing OPENBLAS: $(OPENBLAS)" >&2; exit 1; }
	@test -d "$(WORK)" || { echo "Missing WORK: $(WORK)" >&2; exit 1; }
	@test -f "$(ROOT_DIR)/scripts/run_beast.py" || { echo "Missing scripts/run_beast.py" >&2; exit 1; }
	@test -f "$(ROOT_DIR)/scripts/run_hratebench.py" || { echo "Missing scripts/run_hratebench.py" >&2; exit 1; }
	@test -x "$(ROOT_DIR)/bench.sh" || { echo "Missing or non-executable bench.sh" >&2; exit 1; }
	@echo "OPENBLAS=$(OPENBLAS)"
	@echo "WORK=$(WORK)"
	@echo "PYTHON=$(PYTHON)"

beast: check
	$(PYTHON) "$(ROOT_DIR)/scripts/run_beast.py" --sites $(SITES) $(ARGS)

hratebench: check
	$(PYTHON) "$(ROOT_DIR)/scripts/run_hratebench.py" --sites $(SITES) $(ARGS)

compare: check
	$(PYTHON) "$(ROOT_DIR)/scripts/compare.py" $(ARGS)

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

clean:
	@rm -rf "$(ROOT_DIR)/openblas" "$(ROOT_DIR)/work" "$(ROOT_DIR)/bin" "$(ROOT_DIR)/BUILD_INFO.txt"
	@rm -f "$(ROOT_DIR)"/beast-hrate-bench-linux-x86_64-*.tar.gz
	@echo "Cleaned unpacked bundle artifacts in $(ROOT_DIR)"

distclean: clean
	@rm -rf "$(ROOT_DIR)/venv" "$(ROOT_DIR)/.venv"
	@echo "Removed virtualenvs as well"
