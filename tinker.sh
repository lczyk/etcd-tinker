#!/usr/bin/env bash
# tinker builds etc using custom goproxy

set -eu

GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

info() {
    echo -e "${GREEN}[tinker]${NC} $1"
}
warn() {
    echo -e "${YELLOW}[tinker]${NC} $1"
}
error() {
    echo -e "${RED}[tinker]${NC} $1" >&2
}

DEPENDENCIES=(
    golang.org/x/time@v0.0.0-20210220033141-f8bda1e9f3ba
    golang.org/x/net@v0.38.0
    golang.org/x/text@v0.23.0
    golang.org/x/crypto@v0.36.0
    golang.org/x/sys@v0.31.0
    go.etcd.io/bbolt@v1.3.11
    go.etcd.io/gofail@v0.2.0
    google.golang.org/genproto@v0.0.0-20230822172742-b8732ec3820d
    google.golang.org/genproto/googleapis/api@v0.0.0-20250106144421-5f5ef82da422
    google.golang.org/genproto/googleapis/rpc@v0.0.0-20250115164207-1a7da9e5054f
    google.golang.org/protobuf@v1.36.4
    google.golang.org/grpc@v1.71.1
    go.opentelemetry.io/otel@v1.34.0
    go.opentelemetry.io/otel/sdk@v1.34.0
    go.opentelemetry.io/otel/trace@v1.34.0
    go.opentelemetry.io/otel/exporters/otlp/otlptrace@v1.20.0
    go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracegrpc@v1.20.0
    go.opentelemetry.io/otel/metric@v1.34.0
    go.opentelemetry.io/contrib/instrumentation/google.golang.org/grpc/otelgrpc@v0.46.0
    go.opentelemetry.io/auto/sdk@v1.1.0
    go.opentelemetry.io/proto/otlp@v1.0.0
    github.com/bgentry/speakeasy@v0.1.0
    github.com/cespare/xxhash/v2@v2.3.0
    github.com/sirupsen/logrus@v1.9.3
    github.com/prometheus/client_model@v0.2.0
    github.com/prometheus/client_golang@v1.11.1
    github.com/prometheus/procfs@v0.6.0
    github.com/prometheus/common@v0.26.0
    github.com/spf13/cobra@v1.1.3
    github.com/spf13/pflag@v1.0.5
    github.com/jonboulle/clockwork@v0.2.2
    github.com/grpc-ecosystem/go-grpc-middleware@v1.3.0
    github.com/grpc-ecosystem/grpc-gateway@v1.16.0
    github.com/grpc-ecosystem/grpc-gateway/v2@v2.16.0
    github.com/grpc-ecosystem/go-grpc-prometheus@v1.2.0
    github.com/mattn/go-runewidth@v0.0.9
    github.com/tmc/grpc-websocket-proxy@v0.0.0-20201229170055-e5319fda7802
    github.com/modern-go/concurrent@v0.0.0-20180306012644-bacd9c7ef1dd
    github.com/modern-go/reflect2@v1.0.1
    github.com/olekukonko/tablewriter@v0.0.5
    github.com/cenkalti/backoff/v4@v4.2.1
    github.com/beorn7/perks@v1.0.1
    github.com/gogo/protobuf@v1.3.2
    github.com/gorilla/websocket@v1.4.2
    github.com/russross/blackfriday/v2@v2.0.1
    github.com/json-iterator/go@v1.1.11
    github.com/go-logr/logr@v1.4.2
    github.com/go-logr/stdr@v1.2.2
    github.com/golang-jwt/jwt/v4@v4.5.2
    github.com/shurcoo!l/sanitized_anchor_name@v1.0.0
    github.com/google/btree@v1.0.1
    github.com/google/uuid@v1.6.0
    github.com/soheilhy/cmux@v0.1.5
    github.com/cpuguy83/go-md2man/v2@v2.0.0
    github.com/dustin/go-humanize@v1.0.0
    github.com/coreos/go-semver@v0.3.0
    github.com/coreos/go-systemd/v22@v22.3.2
    github.com/matttproud/golang_protobuf_extensions@v1.0.1
    github.com/urfave/cli@v1.22.4
    github.com/golang/protobuf@v1.5.4
    github.com/golang/groupcache@v0.0.0-20210331224755-41bb18bfe9da
    github.com/xiang90/probing@v0.0.0-20190116061207-43a291ad63a2
    sigs.k8s.io/yaml@v1.2.0
    gopkg.in/yaml.v2@v2.4.0
    gopkg.in/natefinch/lumberjack.v2@v2.0.0
    gopkg.in/cheggaaa/pb.v1@v1.0.28
    go.uber.org/zap@v1.17.0
    go.uber.org/atomic@v1.7.0
    go.uber.org/multierr@v1.6.0
)

declare -A UPSTREAM_URLS=(
    ["golang.org/x/time"]="https://go.googlesource.com/time"
    ["golang.org/x/net"]="https://go.googlesource.com/net"
    ["golang.org/x/text"]="https://go.googlesource.com/text"
    ["golang.org/x/crypto"]="https://go.googlesource.com/crypto"
    ["golang.org/x/sys"]="https://go.googlesource.com/sys"
    ["go.etcd.io/bbolt"]="https://github.com/etcd-io/bbolt"
    ["go.etcd.io/gofail"]="https://github.com/etcd-io/gofail"
    ["google.golang.org/genproto"]="https://github.com/googleapis/go-genproto"
    ["google.golang.org/genproto/googleapis/api"]="https://github.com/googleapis/go-genproto"
    ["google.golang.org/genproto/googleapis/rpc"]="https://github.com/googleapis/go-genproto"
    ["google.golang.org/protobuf"]="https://github.com/protocolbuffers/protobuf-go"
    ["google.golang.org/grpc"]="https://github.com/grpc/grpc-go"
    ["go.opentelemetry.io/otel"]="https://github.com/open-telemetry/opentelemetry-go"
    ["go.opentelemetry.io/otel/sdk"]="https://github.com/open-telemetry/opentelemetry-go"
    ["go.opentelemetry.io/otel/trace"]="https://github.com/open-telemetry/opentelemetry-go"
    ["go.opentelemetry.io/otel/exporters/otlp/otlptrace"]="https://github.com/open-telemetry/opentelemetry-go"
    ["go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracegrpc"]="https://github.com/open-telemetry/opentelemetry-go"
    ["go.opentelemetry.io/otel/metric"]="https://github.com/open-telemetry/opentelemetry-go"
    ["go.opentelemetry.io/contrib/instrumentation/google.golang.org/grpc/otelgrpc"]="https://github.com/open-telemetry/opentelemetry-go-contrib"
    ["go.opentelemetry.io/auto/sdk"]="https://github.com/open-telemetry/opentelemetry-go-instrumentation"
    ["go.opentelemetry.io/proto/otlp"]="https://github.com/open-telemetry/opentelemetry-proto-go"
    ["github.com/bgentry/speakeasy"]="https://github.com/bgentry/speakeasy"
    ["github.com/cespare/xxhash/v2"]="https://github.com/cespare/xxhash"
    ["github.com/sirupsen/logrus"]="https://github.com/sirupsen/logrus"
    ["github.com/prometheus/client_model"]="https://github.com/prometheus/client_model"
    ["github.com/prometheus/client_golang"]="https://github.com/prometheus/client_golang"
    ["github.com/prometheus/procfs"]="https://github.com/prometheus/procfs"
    ["github.com/prometheus/common"]="https://github.com/prometheus/common"
    ["github.com/spf13/cobra"]="https://github.com/spf13/cobra"
    ["github.com/spf13/pflag"]="https://github.com/spf13/pflag"
    ["github.com/jonboulle/clockwork"]="https://github.com/jonboulle/clockwork"
    ["github.com/grpc-ecosystem/go-grpc-middleware"]="https://github.com/grpc-ecosystem/go-grpc-middleware"
    ["github.com/grpc-ecosystem/grpc-gateway"]="https://github.com/grpc-ecosystem/grpc-gateway"
    ["github.com/grpc-ecosystem/grpc-gateway/v2"]="https://github.com/grpc-ecosystem/grpc-gateway"
    ["github.com/grpc-ecosystem/go-grpc-prometheus"]="https://github.com/grpc-ecosystem/go-grpc-prometheus"
    ["github.com/mattn/go-runewidth"]="https://github.com/mattn/go-runewidth"
    ["github.com/tmc/grpc-websocket-proxy"]="https://github.com/tmc/grpc-websocket-proxy"
    ["github.com/modern-go/concurrent"]="https://github.com/modern-go/concurrent"
    ["github.com/modern-go/reflect2"]="https://github.com/modern-go/reflect2"
    ["github.com/olekukonko/tablewriter"]="https://github.com/olekukonko/tablewriter"
    ["github.com/cenkalti/backoff/v4"]="https://github.com/cenkalti/backoff"
    ["github.com/beorn7/perks"]="https://github.com/beorn7/perks"
    ["github.com/gogo/protobuf"]="https://github.com/gogo/protobuf"
    ["github.com/gorilla/websocket"]="https://github.com/gorilla/websocket"
    ["github.com/russross/blackfriday/v2"]="https://github.com/russross/blackfriday"
    ["github.com/json-iterator/go"]="https://github.com/json-iterator/go"
    ["github.com/go-logr/logr"]="https://github.com/go-logr/logr"
    ["github.com/go-logr/stdr"]="https://github.com/go-logr/stdr"
    ["github.com/golang-jwt/jwt/v4"]="https://github.com/golang-jwt/jwt"
    ["github.com/shurcoo!l/sanitized_anchor_name"]="https://github.com/shurcooL/sanitized_anchor_name"
    ["github.com/google/btree"]="https://github.com/google/btree"
    ["github.com/google/uuid"]="https://github.com/google/uuid"
    ["github.com/soheilhy/cmux"]="https://github.com/soheilhy/cmux"
    ["github.com/cpuguy83/go-md2man/v2"]="https://github.com/cpuguy83/go-md2man"
    ["github.com/dustin/go-humanize"]="https://github.com/dustin/go-humanize"
    ["github.com/coreos/go-semver"]="https://github.com/coreos/go-semver"
    ["github.com/coreos/go-systemd/v22"]="https://github.com/coreos/go-systemd"
    ["github.com/matttproud/golang_protobuf_extensions"]="https://github.com/matttproud/golang_protobuf_extensions"
    ["github.com/urfave/cli"]="https://github.com/urfave/cli"
    ["github.com/golang/protobuf"]="https://github.com/golang/protobuf"
    ["github.com/golang/groupcache"]="https://github.com/golang/groupcache"
    ["github.com/xiang90/probing"]="https://github.com/xiang90/probing"
    ["sigs.k8s.io/yaml"]="https://github.com/kubernetes-sigs/yaml"
    ["gopkg.in/yaml.v2"]="https://github.com/go-yaml/yaml"
    ["gopkg.in/natefinch/lumberjack.v2"]="https://github.com/natefinch/lumberjack"
    ["gopkg.in/cheggaaa/pb.v1"]="https://github.com/cheggaaa/pb"
    ["go.uber.org/zap"]="https://github.com/uber-go/zap"
    ["go.uber.org/atomic"]="https://github.com/uber-go/atomic"
    ["go.uber.org/multierr"]="https://github.com/uber-go/multierr"
)

declare -A UPSTREAM_SUBDIRS=(
    ["google.golang.org/genproto/googleapis/api"]="googleapis/api"
    ["google.golang.org/genproto/googleapis/rpc"]="googleapis/rpc"
    ["go.opentelemetry.io/otel/sdk"]="sdk"
    ["go.opentelemetry.io/otel/trace"]="trace"
    ["go.opentelemetry.io/otel/exporters/otlp/otlptrace"]="exporters/otlp/otlptrace"
    ["go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracegrpc"]="exporters/otlp/otlptrace/otlptracegrpc"
    ["go.opentelemetry.io/otel/metric"]="metric"
    ["go.opentelemetry.io/contrib/instrumentation/google.golang.org/grpc/otelgrpc"]="instrumentation/google.golang.org/grpc/otelgrpc"
    ["go.opentelemetry.io/auto/sdk"]="sdk"
    ["go.opentelemetry.io/proto/otlp"]="otlp"
)

# **SIMPLIFIED** function to convert version to checkout tag
# This does not work in every case

function tinker::version_to_checkout_tag() {
    local dep=$1
    local module=$(echo "$dep" | cut -d'@' -f1)
    local version=$(echo "$dep" | cut -d'@' -f2)
    if [[ "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+-[0-9]{14}-[a-f0-9]{12}$ ]]; then
        out=$(echo "$version" | awk -F'-' '{print $3}')
    else
        # check if we have a subpath. if so, add it to the tag
        local subdir="${UPSTREAM_SUBDIRS[$module]:-}"
        if [ -n "$subdir" ]; then
            out="$subdir/$version"
        else
            out="$version"
        fi
    fi
    echo "$out"
}

# use /var/tmp/etcd-tinker as a working directory
WORKDIR="/var/tmp/etcd-tinker"

function tinker::setup_modcache() {
    # for each dep clone it to the workdir/clones and checkout the right tag
    mkdir -p "$WORKDIR/clones"

    # for each dependency print its upstream url, checkout tag, and subdir
    for dep in "${DEPENDENCIES[@]}"; do
        module=$(echo "$dep" | cut -d'@' -f1)
        version=$(echo "$dep" | cut -d'@' -f2)
        url=${UPSTREAM_URLS["$module"]}
        tag=$(tinker::version_to_checkout_tag "$dep")
        clone_dir="$WORKDIR/clones/$module@$version"
        
        # check if the dir already exists
        if [ -d "$clone_dir" ]; then
            info "$module already cloned, skipping"
            continue
        fi
        info "Cloning $module from $url at tag/commit $tag"
        if git ls-remote --tags "$url" | grep -q "refs/tags/$tag$"; then
            # it's a tag
            git clone --branch "$tag" --depth 1 "$url" "$clone_dir" 2>/dev/null
        else
            # not a tag but a commit hash
            git clone "$url" "$clone_dir"
            git -C "$clone_dir" checkout "$tag" 2>/dev/null
        fi

        # remove .git directory to save space
        rm -rf "$clone_dir/.git"

        # if the module has a subdir, cd into it
        local subdir="${UPSTREAM_SUBDIRS[$module]:-}"
        if [ -n "$subdir" ]; then
            info "Entering subdir $subdir for module $module"
            local tmp_dir=$(mktemp -d)
            mv "$clone_dir/$subdir"/* "$tmp_dir/"
            rm -rf "$clone_dir"
            mv "$tmp_dir" "$clone_dir"
            rm -rf "$tmp_dir"
        fi

        # for each sutree with a go.mod file, remove it
        non_root_go_mod_files=$(find "$clone_dir" -name "go.mod" ! -path "$clone_dir/go.mod")
        for go_mod_file in $non_root_go_mod_files; do
            local subtree_dir=$(dirname "$go_mod_file")
            info "Removing subtree at $subtree_dir for module $module"
            rm -rf "$subtree_dir"
        done

        # remove any go.sum files to avoid interference
        # find "$WORKDIR/clones/$module" -name "go.sum" -type f -exec rm -f {} \;
    done


    local modcache_dir="$WORKDIR/proxy_modcache"
    info "making a modcache at $modcache_dir"
    mkdir -p "$modcache_dir"
    mkdir -p "$modcache_dir/caches"

    # we need to make a directory structure like the above, for all the dependencies
    local _time=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    for dep in "${DEPENDENCIES[@]}"; do
        module=$(echo "$dep" | cut -d'@' -f1)
        version=$(echo "$dep" | cut -d'@' -f2)
        info "Creating modcache structure for $module@$version"
        mkdir -p "$modcache_dir/caches/$module/@v/"
        clone_dir="$WORKDIR/clones/$module@$version"
        
        # make the .info file
        local info_file="$modcache_dir/caches/$module/@v/$version.info"
        if [ ! -f "$info_file" ]; then
            echo "{\"Version\":\"$version\",\"Time\":\"$_time\"}" > "$info_file"
        fi
        
        # copy over the .mod file from the cloned repo
        local mod_file_src="$clone_dir/go.mod"
        local mod_file_dst="$modcache_dir/caches/$module/@v/$version.mod"
        if [ ! -f "$mod_file_dst" ]; then
            if [ -f "$mod_file_src" ]; then
                cp "$mod_file_src" "$mod_file_dst"
            else
                info "No go.mod found for $module, creating a minimal one"
                echo "module $module" > "$mod_file_dst"
            fi
        fi
        
        # create a zip file of the cloned repo
        # make sure to preserve the directory structure inside the zip
        # so that, for 
        local zip_file="$modcache_dir/caches/$module/@v/$version.zip"
        local mod_file_module_name=$(grep "^module " "$mod_file_dst" | awk '{print $2}')
        if [ ! -f "$zip_file" ]; then
            local tmpdir=$(mktemp -d)
            mkdir -p "$tmpdir/$mod_file_module_name@$version"
            cp -r "$clone_dir/"* "$tmpdir/$mod_file_module_name@$version/"
            (
                cd "$tmpdir" || exit 1
                zip -r "$zip_file" "$mod_file_module_name@$version" >/dev/null 2>&1
            )
            rm -rf "$tmpdir"
        fi
    done
}

GOPROXY_ADDRESS=""

function tinker::find_free_port() {
    local port=8000
    while true; do
        if ! lsof -i:"$port" >/dev/null 2>&1; then
            echo "$port"
            return
        fi
        port=$((port + 1))
    done
}


function tinker::launch_goproxy_server() {
    set -x
    local pidfile="$WORKDIR/goproxy.pid"
    local logfile="$WORKDIR/goproxy.log"

    local goproxy_env=(
        GOPROXY="off"
        GOSUMDB="off"
        GOMODCACHE="$WORKDIR/proxy_modcache"
    )
    (
        cd "$WORKDIR/proxy_modcache" || exit 1
        nohup env "${goproxy_env[@]}" goproxy server --address "$GOPROXY_ADDRESS" > "$logfile" 2>&1 &
        local goproxy_pid=$!
        echo "$goproxy_pid" > "$pidfile"
        sleep 1 # give it a moment to start
        info "Launched goproxy server with PID $goproxy_pid"
    )
    set +x
}

# etcd source is at this scripts location
ETCD_SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

function tinker::compile_etcd() {
    info "Compiling etcd with custom goproxy..."
    info "Etcd source directory: $ETCD_SOURCE_DIR"
    info "Go version: $(go version)"

    # clean up any previous build artifacts
    (
        cd "$ETCD_SOURCE_DIR" || exit 1
        rm -rf bin
    )

    # use clean modcache
    local compile_modcache="$WORKDIR/compile_modcache"
    GOMODCACHE="$compile_modcache" go clean -modcache
    local compile_gocache="$WORKDIR/compile_gocache"
    GOCACHE="$compile_gocache" go clean -cache

    info "using proxy at $GOPROXY_ADDRESS"

    local compile_env=(
        GOSUMDB="https://$GOPROXY_ADDRESS/sumdb"
        # GONOSUMDB="*"
        GOPROXY="http://$GOPROXY_ADDRESS"
        # GOPROXY=""
        GOMODCACHE="$compile_modcache"
        GOTOOLCHAIN="local"
        GOCACHE="$compile_gocache"
        GOINSECURE="$GOPROXY_ADDRESS"
    )
    (
        cd "$ETCD_SOURCE_DIR" || exit 1
        info "Running make in $ETCD_SOURCE_DIR with modified environment..."
        env "${compile_env[@]}" make
    )   
}
# cloud.google.com/go v0.26.0/go.mod h1:aQUYkXzVsufM+DwF1aE+0xfcU+56JwCaLick0ClmMTw=
# cloud.google.com/go v0.34.0/go.mod h1:aQUYkXzVsufM+DwF1aE+0xfcU+56JwCaLick0ClmMTw=
# cloud.google.com/go v0.38.0/go.mod h1:990N+gfupTy94rShfmMCWGDn0LpTmnzTp2qbd1dvSRU=
# cloud.google.com/go v0.44.1/go.mod h1:iSa0KzasP4Uvy3f1mN/7PiObzGgflwredwwASm/v6AU=
# cloud.google.com/go v0.44.2/go.mod h1:60680Gw3Yr4ikxnPRS/oxxkBccT6SA1yMk63TGekxKY=
# cloud.google.com/go v0.45.1/go.mod h1:RpBamKRgapWJb87xiFSdk4g1CME7QZg3uwTez+TSTjc=
# cloud.google.com/go v0.46.3/go.mod h1:a6bKKbmY7er1mI7TEI4lsAkts/mkhTSZK8w33B4RAg0=
# cloud.google.com/go/bigquery v1.0.1/go.mod h1:i/xbL2UlR5RvWAURpBYZTtm/cXjCha9lbfbpx4poX+o=
# cloud.google.com/go/compute/metadata v0.6.0 h1:A6hENjEsCDtC1k8byVsgwvVcioamEHvZ4j01OwKxG9I=
# cloud.google.com/go/compute/metadata v0.6.0/go.mod h1:FjyFAW1MW0C203CEOMDTu3Dk1FlqW3Rga40jzHL4hfg=
# cloud.google.com/go/datastore v1.0.0/go.mod h1:LXYbyblFSglQ5pkeyhO+Qmw7ukd3C+pD7TKLgZqpHYE=
# cloud.google.com/go/firestore v1.1.0/go.mod h1:ulACoGHTpvq5r8rxGJ4ddJZBZqakUQqClKRT5SZwBmk=
# cloud.google.com/go/pubsub v1.0.1/go.mod h1:R0Gpsv3s54REJCy4fxDixWD93lHJMoZTyQ2kNxGRt3I=
# cloud.google.com/go/storage v1.0.0/go.mod h1:IhtSnM/ZTZV8YYJWCY8RULGVqBDmpoyjwiyrjsg+URw=
# dmitri.shuralyov.com/gpu/mtl v0.0.0-20190408044501-666a987793e9/go.mod h1:H6x//7gZCb22OMCxBHrMx7a5I7Hp++hsVxbQ4BYO7hU=
# github.com/BurntSushi/toml v0.3.1/go.mod h1:xHWCNGjB5oqiDr8zfno3MHue2Ht5sIBksp03qcyfWMU=
# github.com/BurntSushi/xgb v0.0.0-20160522181843-27f122750802/go.mod h1:IVnqGOEym/WlBOVXweHU+Q+/VP0lqqI8lqeDx9IjBqo=
# github.com/OneOfOne/xxhash v1.2.2/go.mod h1:HSdplMjZKSmBqAxg5vPj2TmRDmfkzw+cTzAElWljhcU=
# github.com/alecthomas/template v0.0.0-20160405071501-a0175ee3bccc/go.mod h1:LOuyumcjzFXgccqObfd/Ljyb9UuFJ6TxHnclSeseNhc=
# github.com/alecthomas/template v0.0.0-20190718012654-fb15b899a751/go.mod h1:LOuyumcjzFXgccqObfd/Ljyb9UuFJ6TxHnclSeseNhc=
# github.com/alecthomas/units v0.0.0-20151022065526-2efee857e7cf/go.mod h1:ybxpYRFXyAe+OPACYpWeL0wqObRcbAqCMya13uyzqw0=
# github.com/alecthomas/units v0.0.0-20190717042225-c3de453c63f4/go.mod h1:ybxpYRFXyAe+OPACYpWeL0wqObRcbAqCMya13uyzqw0=
# github.com/alecthomas/units v0.0.0-20190924025748-f65c72e2690d/go.mod h1:rBZYJk541a8SKzHPHnH3zbiI+7dagKZ0cgpgrD7Fyho=
# github.com/armon/circbuf v0.0.0-20150827004946-bbbad097214e/go.mod h1:3U/XgcO3hCbHZ8TKRvWD2dDTCfh9M9ya+I9JpbB7O8o=
# github.com/armon/go-metrics v0.0.0-20180917152333-f0300d1749da/go.mod h1:Q73ZrmVTwzkszR9V5SSuryQ31EELlFMUz1kKyl939pY=
# github.com/armon/go-radix v0.0.0-20180808171621-7fddfc383310/go.mod h1:ufUuZ+zHj4x4TnLV4JWEpy2hxWSpsRywHrMgIH9cCH8=
# github.com/beorn7/perks v0.0.0-20180321164747-3a771d992973/go.mod h1:Dwedo/Wpr24TaqPxmxbtue+5NUziq4I4S80YR8gNf3Q=
# github.com/beorn7/perks v1.0.0/go.mod h1:KWe93zE9D1o94FZ5RNwFwVgaQK1VOXiVxmqh+CedLV8=
# github.com/beorn7/perks v1.0.1 h1:VlbKKnNfV8bJzeqoa4cOKqO6bYr3WgKZxO8Z16+hsOM=
# github.com/beorn7/perks v1.0.1/go.mod h1:G2ZrVWU2WbWT9wwq4/hrbKbnv/1

function tinker::patch_go_sums() {
    # we need to patch go.sums in etcd source directory
    all_go_sum_files=$(find "$ETCD_SOURCE_DIR" -name "go.sum" -type f)
    for dep in "${DEPENDENCIES[@]}"; do
        local module=$(echo "$dep" | cut -d'@' -f1)
        local version=$(echo "$dep" | cut -d'@' -f2)
        local zip_file="$WORKDIR/proxy_modcache/caches/$module/@v/$version.zip"
        local hash=$(h1 "$zip_file")
        local go_mod_file="$WORKDIR/proxy_modcache/caches/$module/@v/$version.mod"
        local mod_file_module_name=$(grep "^module " "$go_mod_file" | awk '{print $2}')        
        local line="$mod_file_module_name $version $hash"
        local pattern="^$mod_file_module_name $version h1:.*$"
        info "Patching go.sum for $mod_file_module_name@$version"
        for go_sum_file in $all_go_sum_files; do
            tinker::update_go_sum_file "$go_sum_file" "$pattern" "$line"
        done
        # need to repeat for the go.mod files as well
        hash=$(h1 "$go_mod_file")
        line="$mod_file_module_name $version/go.mod $hash"
        pattern="^$mod_file_module_name $version/go.mod h1:.*$"
        info "Patching go.sum for $mod_file_module_name@$version go.mod"
        for go_sum_file in $all_go_sum_files; do
            tinker::update_go_sum_file "$go_sum_file" "$pattern" "$line"
        done
    done
}

# func Hash1(files []string, open func(string) (io.ReadCloser, error)) (string, error) {
# 	h := sha256.New()
# 	files = append([]string(nil), files...)
# 	slices.Sort(files)
# 	for _, file := range files {
# 		if strings.Contains(file, "\n") {
# 			return "", errors.New("dirhash: filenames with newlines are not supported")
# 		}
# 		r, err := open(file)
# 		if err != nil {
# 			return "", err
# 		}
# 		hf := sha256.New()
# 		_, err = io.Copy(hf, r)
# 		r.Close()
# 		if err != nil {
# 			return "", err
# 		}
# 		fmt.Fprintf(h, "%x  %s\n", hf.Sum(nil), file)
# 	}
# 	return "h1:" + base64.StdEncoding.EncodeToString(h.Sum(nil)), nil
# }



# I wasn't knowing until yesterday but I spent sometime on this to find out how to calculate checksums for go modules.

# Thanks to @JimB who helped a lot in the chat with go.mod file. I took inspiration from that & found how to calculate checksums for modules too.

# I found the way it works is ::

#     Calculate the sha256sum of each file content in the module directory
#     format the above calculated sha2sum followed by two spaces, filename and the new line (fmt.Fprintf(h, "%x  %s\n", hf.Sum(nil), file). It's taken from here
#     Now calculate the sha256sum for all the files together
#     Convert above hex output into binary mode with xxd (on *unix systems, if you do programmatically, base64 could be encoded directly from byte array)
#     Encode it with base64
#     Compare the output with checksum in go.sum file

# For go.mod file it's relatively easy to calculate with below bash command ::

# harsha$ sha256sum $(find go.mod -type f | sort) | sha256sum | xxd -r -p | base64
# oPkhp1MJrh7nUepCBck5+mAzfO9JrbApNNgaTdGDITg=

# This matches the checksum defined in go.sum file using golang.org/x/sys module v0.12.0 version.

# Only thing one needs to be aware is the path of the go.mod shouldn't be passed as it can also influence the sha256sum calculation in 2nd iteration.

# For module directory verification, the process is almost same except the file name as go verifies it bit differently compared to go.mod. From here, to calculate the hash of directory followed by prefix of the module path like mod.Path+"@"+mod.Version which translates to golang.org/x/sys@v0.12.0 for sys module.

#  harsha $ sha256sum $(find /Users/hmusanalli/go/pkg/mod/golang.org/x/sys@v0.12.0 -type f | sort ) | sed 's#/Users/hmusanalli/go/pkg/mod/##' | sha256sum | xxd -r -p | base64       
#  CM0HF96J0hcLAwsHPJZjfdNzs0gftsLfgKt57wWHJ0o=

# The sed here trims filepath from absolute path /Users/hmusanalli/go/pkg/mod/golang.org/x/sys@v0.12.0 to golang.org/x/sys@v0.12.0 (mod path)

# I could verify the same with golang too by targeting HashDir function here

# func TestHashDir2(t *testing.T) {
#   out, err := HashDir("/Users/hmusanalli/go/pkg/mod/golang.org/x/sys@v0.12.0", "golang.org/x/sys@v0.12.0", Hash1)
#   if err != nil {
#     t.Fatalf("HashDir: %v", err)
#   }

#   want := "h1:CM0HF96J0hcLAwsHPJZjfdNzs0gftsLfgKt57wWHJ0o="
#   if out != want {
#     t.Errorf("HashDir(...) = %s, want %s", out, want)
#   }
# }

# Go Documentation here is very clear except on how to find the prefix to calculate HashDir


function tinker::go_sum_hash() {
    local path=$1
    # is it a file or directory
    if [ -d "$path" ]; then
        local tmp_file=$(mktemp)
        find "$path" -type f -print0 | sort -z | xargs -0 sha256sum | awk '{print $1}' | sha256sum | cut -d' ' -f1 | xxd -r -p | base64 | awk '{print "h1:"$0}' > "$tmp_file"
        cat "$tmp_file"
        rm -f "$tmp_file"
    else
        sha256sum "$path" | cut -d' ' -f1 | xxd -r -p | base64 | awk '{print "h1:"$0}'
    fi
}

function tinker::update_go_sum_file() {
    local go_sum_file=$1
    local pattern=$2
    local line=$3

    if grep -qE "$pattern" "$go_sum_file"; then
        info "Updating existing entry in $go_sum_file: $line"
        sed -i.bak -E "s|$pattern|$line|" "$go_sum_file"
        rm -f "$go_sum_file.bak"
    fi
}

function tinker::cleanup() {
    info "Cleaning up..."
    local pidfile="$WORKDIR/goproxy.pid"
    if [ -f "$pidfile" ]; then
        local goproxy_pid
        goproxy_pid=$(cat "$pidfile")
        info "Killing goproxy server with PID $goproxy_pid"
        kill "$goproxy_pid" 2>/dev/null || true
        rm -f "$pidfile"
    fi
    info "Cleanup complete."
}

function tinker::main() {
    echo "Using working directory: $WORKDIR"

    tinker::setup_modcache
    GOPROXY_ADDRESS="localhost:$(tinker::find_free_port)"
    info "Using GOPROXY address: $GOPROXY_ADDRESS"
    tinker::launch_goproxy_server
    tinker::patch_go_sums
    tinker::compile_etcd

    trap 'tinker::cleanup' EXIT
}

tinker::main "$@"