#!/bin/bash
# Enable Mode A/C decoding (--modeac) in the local ADS-B decoder (readsb or dump1090-fa).
#
# The DutchRadar feed client can only forward Mode A/C messages that the decoder
# itself puts on its Beast output (port 30005), so the decoder needs --modeac too.
# Note: every program reading port 30005 (other feeders included) will then receive
# Mode A/C messages as well.
#
# Usage: sudo bash /usr/local/share/dutchradar/enable-modeac-decoder.sh
# Exit code: 0 = enabled or already enabled, 1 = nothing changed (see message)

if [ "$(id -u)" != "0" ]; then
    echo "This script must be ran using sudo or as root."
    exit 1
fi

# CONF_DIR only exists for testing, normally /etc/default
CONF_DIR="${CONF_DIR:-/etc/default}"

# add --modeac to the first of the given variables that exists in the file
# addModeac <file> <variable>...
function addModeac() {
    local file="$1" var
    shift
    for var in "$@"; do
        if grep -qs -e "^${var}=\"[[:space:]]*\"[[:space:]]*$" "$file"; then
            sed -i -e "s|^${var}=\"[[:space:]]*\"[[:space:]]*$|${var}=\"--modeac\"|" "$file"
        elif grep -qs -e "^${var}=\".*\"[[:space:]]*$" "$file"; then
            sed -i -e "s|^\(${var}=\".*\)\"[[:space:]]*$|\1 --modeac\"|" "$file"
        elif grep -qs -e "^${var}=[[:space:]]*$" "$file"; then
            sed -i -e "s|^${var}=[[:space:]]*$|${var}=\"--modeac\"|" "$file"
        else
            continue
        fi
        echo "Added --modeac to ${var} in ${file}"
        return 0
    done
    return 1
}

# configureDecoder <service> <config file> <variable>...
function configureDecoder() {
    local service="$1" file="$2"
    shift 2

    if [[ ! -f "$file" ]]; then
        echo "$service: $file not found, please add --modeac to the decoder options manually."
        return 1
    fi
    if grep -v -e '^[[:space:]]*#' "$file" | grep -qs -E -e '--modeac([[:space:]"]|$)'; then
        echo "$service: --modeac is already enabled in $file, nothing to do."
        return 0
    fi

    local backup
    backup="$file.bak-modeac-$(date +%Y%m%d-%H%M%S)"
    cp -a "$file" "$backup"

    if ! addModeac "$file" "$@"; then
        echo "$service: none of these settings were found in $file: $*"
        echo "Please add --modeac to the decoder options manually."
        rm -f "$backup"
        return 1
    fi
    echo "Backup of the old configuration: $backup"

    if [[ -f /boot/piaware-config.txt ]] && [[ "$service" == dump1090-fa ]]; then
        echo "WARNING: this looks like a PiAware SD card image, it may regenerate $file on boot"
        echo "and remove --modeac again."
    fi

    if systemctl is-active "$service" &>/dev/null; then
        systemctl restart "$service"
        sleep 2
        if pgrep -a "$service" 2>/dev/null | grep -qs -E -e '--modeac( |$)'; then
            echo "$service restarted, Mode A/C decoding is active."
        else
            echo "$service restarted, but --modeac is not visible in the running process."
            echo "Check with: sudo systemctl status $service"
        fi
    else
        echo "$service is not running, the setting will be used when it is started."
    fi
    return 0
}

if systemctl is-active readsb &>/dev/null || { [[ -f "$CONF_DIR/readsb" ]] && ! systemctl is-active dump1090-fa &>/dev/null; }; then
    configureDecoder readsb "$CONF_DIR/readsb" DECODER_OPTIONS RECEIVER_OPTIONS
    exit $?
elif systemctl is-active dump1090-fa &>/dev/null || [[ -f "$CONF_DIR/dump1090-fa" ]]; then
    configureDecoder dump1090-fa "$CONF_DIR/dump1090-fa" EXTRA_OPTIONS DECODER_OPTIONS
    exit $?
else
    echo "No readsb or dump1090-fa decoder found on this device."
    echo "If your decoder runs elsewhere (another device, docker), add --modeac to its options there."
    exit 1
fi
