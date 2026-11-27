.DEFAULT_GOAL := help
export PYTHONDONTWRITEBYTECODE := 1
CONFIG ?= config/example.yaml
LOCK ?= inputs.image.lock.json
OUTPUT ?= out/fedora-bpi-m4.raw
ROOT_SIZE_MIB ?= 2048
.PHONY: help request image check test flash clean clean-hard
help:
	@echo 'Complete published RPM lock; make image / check / test. Flashing is manual.'
request:
	python3 -m bpi_image.build_config --config $(CONFIG) --lock $(LOCK) --root-size-mib $(ROOT_SIZE_MIB) --write-request work/requests/server.json
image: request
	./build-image --request work/requests/server.json --output $(OUTPUT) --replace
check: request
	./build-image --request work/requests/server.json --output $(OUTPUT) --check
test:
	python3 -m unittest discover -s tests -v
flash:
	@echo 'Operator only: follow docs/FLASH.md with your selected whole SD device.'
clean:
	rm -rf -- work
	rm -f -- $(OUTPUT) $(OUTPUT).sha256 $(OUTPUT).manifest.json
clean-hard:
	git clean -dffX
