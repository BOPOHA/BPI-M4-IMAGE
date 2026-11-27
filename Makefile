.DEFAULT_GOAL := help
CONFIG ?= $(if $(wildcard config/local.json),config/local.json,config/example.json)
LOCK ?= inputs.image.lock.json
OUTPUT ?= out/fedora-bpi-m4.raw
ROOT_SIZE_MIB ?= 2048
.PHONY: help request image check test flash clean clean-hard refresh-copr refresh-fedora
help:
	@echo 'make image / check / test; refresh-copr BUILDS="ID ID ID"; refresh-fedora. Flashing is manual.'
request:
	./scripts/prepare-image-request.bash --config "$(CONFIG)" --lock "$(LOCK)" --root-size-mib "$(ROOT_SIZE_MIB)" $(if $(SSH_KEY),--ssh-key "$(SSH_KEY)") --write-request work/requests/server.json
image: request
	./build-image --request work/requests/server.json --output "$(OUTPUT)" --replace
check: request
	./build-image --request work/requests/server.json --output "$(OUTPUT)" --check
refresh-copr:
	./scripts/refresh-copr-lock.bash --lock "$(LOCK)" $(BUILDS)
refresh-fedora:
	./scripts/refresh-fedora-urls.bash "$(LOCK)"
test:
	bash tests/run.bash
flash:
	@echo 'Operator only: follow docs/FLASH.md with your selected whole SD device.'
clean:
	rm -rf -- work
	rm -f -- "$(OUTPUT)" "$(OUTPUT).sha256" "$(OUTPUT).manifest.json"
clean-hard:
	git clean -dffX
