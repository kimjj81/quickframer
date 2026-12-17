PREFIX ?= /usr/local
BIN := .build/release/quickframer

.PHONY: build install uninstall quick-action clean

build:
	swift build -c release

install: build
	install -d $(PREFIX)/bin
	install -m 755 $(BIN) $(PREFIX)/bin/quickframer

uninstall:
	rm -f $(PREFIX)/bin/quickframer

quick-action: build
	$(BIN) install-quick-action

clean:
	rm -rf .build
