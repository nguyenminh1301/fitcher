#!/bin/sh
# Command-line launcher for the fitcher image: one short command instead of a long `docker run`.
# It only wraps Docker, so every file it creates lives in the Docker volume (default: fitcher-data).
# Settings come from environment variables; see `fitcher help`.
set -eu

NAME=${FITCHER_CONTAINER:-fitcher}
IMAGE=${FITCHER_IMAGE:-ghcr.io/nguyenminh1301/fitcher}
VOLUME=${FITCHER_VOLUME:-fitcher-data}
PORT=${FITCHER_PORT:-3000}
WAIT_SECONDS=${FITCHER_WAIT_SECONDS:-180}

die() {
    echo "fitcher: $*" >&2
    exit 1
}

need_docker() {
    command -v docker >/dev/null 2>&1 || die "Docker is not installed. Install it from https://docs.docker.com/get-docker/ and run this again."
    docker info >/dev/null 2>&1 || die "Docker is installed but not running, or this user cannot reach it."
}

container_exists() {
    docker container inspect "$NAME" >/dev/null 2>&1
}

container_running() {
    [ "$(docker container inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null || echo false)" = "true" ]
}

# The port the container publishes, which stays what it was when the container was created.
published_port() {
    docker port "$NAME" 3000/tcp 2>/dev/null | sed -n '1s/.*://p'
}

url() {
    port=$(published_port)
    echo "http://localhost:${port:-$PORT}"
}

create_container() {
    case "$PORT" in
        '' | *[!0-9]*) die "FITCHER_PORT must be a number, got '$PORT'." ;;
    esac
    # host.docker.internal lets the container reach a model server or database on this computer;
    # Docker Desktop provides the name already, and on Linux this maps it to the host.
    docker run -d --name "$NAME" --restart unless-stopped \
        -p "127.0.0.1:${PORT}:3000" \
        -v "${VOLUME}:/data" \
        --add-host=host.docker.internal:host-gateway \
        "$IMAGE" >/dev/null
}

wait_until_healthy() {
    echo "Waiting for fitcher to start..."
    waited=0
    while [ "$waited" -lt "$WAIT_SECONDS" ]; do
        status=$(docker container inspect -f '{{.State.Health.Status}}' "$NAME" 2>/dev/null || echo unknown)
        if [ "$status" = "healthy" ]; then
            return 0
        fi
        if ! container_running; then
            echo "fitcher: the container stopped. Last log lines:" >&2
            docker logs --tail 20 "$NAME" >&2 || true
            exit 1
        fi
        sleep 2
        waited=$((waited + 2))
    done
    die "fitcher did not become healthy within ${WAIT_SECONDS}s. Run 'fitcher logs' to see why."
}

open_browser() {
    target=$(url)
    if command -v xdg-open >/dev/null 2>&1; then
        xdg-open "$target" >/dev/null 2>&1 || true
    elif command -v open >/dev/null 2>&1; then
        open "$target" >/dev/null 2>&1 || true
    else
        echo "Open $target in your browser."
    fi
}

cmd_start() {
    need_docker
    if container_running; then
        echo "fitcher is already running at $(url)"
        return 0
    fi
    if container_exists; then
        docker start "$NAME" >/dev/null
    else
        echo "Starting fitcher (the first start downloads the image)..."
        create_container
    fi
    wait_until_healthy
    echo "fitcher is running at $(url)"
}

cmd_stop() {
    need_docker
    container_exists || die "fitcher is not installed here. Run 'fitcher start' first."
    docker stop "$NAME" >/dev/null
    echo "fitcher stopped. Your data stays in the '$VOLUME' volume."
}

cmd_status() {
    need_docker
    if ! container_exists; then
        echo "fitcher is not installed here. Run 'fitcher start'."
        return 0
    fi
    state=$(docker container inspect -f '{{.State.Status}}' "$NAME")
    health=$(docker container inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$NAME")
    echo "state:  $state (health: $health)"
    echo "url:    $(url)"
    echo "image:  $(docker container inspect -f '{{.Config.Image}}' "$NAME")"
    echo "volume: $VOLUME"
}

cmd_logs() {
    need_docker
    container_exists || die "fitcher is not installed here. Run 'fitcher start' first."
    exec docker logs -f --tail 100 "$NAME"
}

cmd_upgrade() {
    need_docker
    echo "Downloading the latest image..."
    docker pull "$IMAGE"
    if container_exists; then
        port=$(published_port)
        [ -z "$port" ] || PORT=$port
        docker stop "$NAME" >/dev/null 2>&1 || true
        docker rm "$NAME" >/dev/null
    fi
    create_container
    wait_until_healthy
    echo "fitcher is upgraded and running at $(url)"
}

cmd_backup() {
    need_docker
    container_running || die "fitcher must be running to back it up. Run 'fitcher start'."
    stamp=$(date +%Y%m%d-%H%M%S)
    docker exec "$NAME" fitcher backup --output "/data/backups/$stamp" "$@"
    docker cp "$NAME:/data/backups/$stamp.tar.gz" "./fitcher-backup-$stamp.tar.gz"
    echo "Backup written to ./fitcher-backup-$stamp.tar.gz"
}

# Runs a job inside the container, for example: fitcher job migrate
cmd_job() {
    need_docker
    container_running || die "fitcher must be running. Run 'fitcher start'."
    exec docker exec "$NAME" fitcher "$@"
}

cmd_remove() {
    need_docker
    delete_data=no
    [ "${1:-}" = "--delete-data" ] && delete_data=yes
    if container_exists; then
        docker rm -f "$NAME" >/dev/null
        echo "Removed the fitcher container."
    fi
    if [ "$delete_data" = yes ]; then
        printf "This permanently deletes every source, conversation and key in '%s'.\nType the volume name to confirm: " "$VOLUME"
        read -r answer
        [ "$answer" = "$VOLUME" ] || die "Not confirmed. The data was kept."
        docker volume rm "$VOLUME" >/dev/null
        echo "Deleted the '$VOLUME' volume."
    else
        echo "Your data stays in the '$VOLUME' volume. Add --delete-data to delete it too."
    fi
}

cmd_help() {
    cat <<EOF
Usage: fitcher <command>

Commands:
  start               Start fitcher, downloading it on the first run
  stop                Stop fitcher; your data is kept
  open                Open fitcher in the browser
  status              Show whether fitcher runs, its address and its volume
  logs                Follow the logs
  upgrade             Download the latest image and restart on the same data
  backup [options]    Save the data to ./fitcher-backup-<time>.tar.gz
  job <name> [args]   Run a job inside the container, such as 'migrate'
  remove              Remove the container and keep the data
  remove --delete-data  Also delete the data volume, after asking
  help                Show this text

Settings (environment variables):
  FITCHER_PORT        Port on this computer, default 3000 (read when the container is created)
  FITCHER_IMAGE       Image to run, default ghcr.io/nguyenminh1301/fitcher
  FITCHER_VOLUME      Docker volume for the data, default fitcher-data
  FITCHER_CONTAINER   Container name, default fitcher
EOF
}

command=${1:-help}
[ $# -eq 0 ] || shift
case "$command" in
    start | up) cmd_start ;;
    stop | down) cmd_stop ;;
    open) need_docker; container_running || cmd_start; open_browser ;;
    status | ps) cmd_status ;;
    logs) cmd_logs ;;
    upgrade | update) cmd_upgrade ;;
    backup) cmd_backup "$@" ;;
    job) cmd_job "$@" ;;
    remove | rm | uninstall) cmd_remove "$@" ;;
    help | -h | --help) cmd_help ;;
    *) echo "fitcher: unknown command '$command'" >&2; cmd_help >&2; exit 2 ;;
esac
