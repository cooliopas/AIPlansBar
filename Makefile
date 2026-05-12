SHELL := /bin/bash

.PHONY: build dev release run restart stop start

dev:
	./Scripts/dev_run.sh

start: dev

run: dev

release:
	./Scripts/package_app.sh release

restart:
	./Scripts/compile_and_run.sh

stop:
	pkill -x AIPlansBar 2>/dev/null || true
	pkill -f "AIPlansBar.app/Contents/MacOS/AIPlansBar" 2>/dev/null || true

build:
	swift build
