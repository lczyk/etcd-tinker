.DEFAULT_GOAL := help
.SUFFIXES:

.PHONY: help
help:  ## Show this help message
	@awk 'BEGIN {FS = ":.*##"; printf "Usage:\n  make \033[36m<target>\033[0m\n\nTargets:\n"} /^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

.PHONY: check
check: tinker  ## Check if the vendored dependencies are correct
	go clean -cache && go clean -modcache
	GOSUMDB=off GOPROXY=off GOTOOLCHAIN=local ${MAKE} -C work build
	go clean -cache && go clean -modcache
	GOSUMDB=off GOPROXY=off GOTOOLCHAIN=local ${MAKE} -C work test

.PHONY: tinker
tinker:  ## Tinker with the vendored dependencies
	python3 tinker.py

.PHONY: shell
shell: tinker  ## Shell into a container with the vendored dependencies
	docker build -f dockerfile -t etcd-vendored-build .
	docker run -it --rm --network none etcd-vendored-build

.PHONY: clean
clean:  ## Clean up the work directory
	rm -rf work