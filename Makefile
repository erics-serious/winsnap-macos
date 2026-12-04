# Convenience targets — run `make help` for the list.

.PHONY: help build test app install uninstall run clean

help:
	@echo "make build      Debug build"
	@echo "make test       Run the unit tests"
	@echo "make app        Build build/WinSnap.app (release, universal)"
	@echo "make install    Build and install in /Applications, then launch"
	@echo "make uninstall  Remove WinSnap and its settings"
	@echo "make run        Run the debug build from the terminal"
	@echo "make clean      Delete build products"

build:
	swift build

test:
	swift test

app:
	scripts/build-app.sh

install:
	scripts/install.sh

uninstall:
	scripts/uninstall.sh

run: build
	swift run WinSnap

clean:
	rm -rf .build build
