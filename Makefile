.PHONY: all fetch integrate build gate package clean

all: fetch integrate build gate package

fetch:
	./scripts/fetch.sh

integrate:
	./scripts/integrate.sh

build:
	./scripts/build.sh

gate:
	./scripts/abi-gate.sh

package:
	./scripts/package-ak3.sh

clean:
	rm -rf work dist
