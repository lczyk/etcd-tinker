run: tinker
	go clean -cache && go clean -modcache
	GOSUMDB=off GOPROXY=off GOTOOLCHAIN=local ${MAKE} -C work build

tinker:
	python3 tinker2.py

clean:
	rm -rf work