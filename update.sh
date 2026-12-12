#!/bin/bash

#####################################################################################
#                        DutchRadar.nl Update/SETUP SCRIPT                          #
#####################################################################################
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
#                                                                                   #
# Copyright (c) 2025 DutchRadar.nl                                                  #
#                                                                                   #
# Permission is hereby granted, free of charge, to any person obtaining a copy      #
# of this software and associated documentation files (the "Software"), to deal     #
# in the Software without restriction, including without limitation the rights      #
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell         #
# copies of the Software, and to permit persons to whom the Software is             #
# furnished to do so, subject to the following conditions:                          #
#                                                                                   #
# The above copyright notice and this permission notice shall be included in all    #
# copies or substantial portions of the Software.                                   #
#                                                                                   #
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR        #
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,          #
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE       #
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER            #
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,     #
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE     #
# SOFTWARE.                                                                         #
#                                                                                   #
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

set -e
trap 'echo "------------"; echo "[ERROR] Error in line $LINENO when executing: $BASH_COMMAND"' ERR
renice 10 $$ &>/dev/null

if [[ $1 == reinstall ]]; then
    REINSTALL=yes
fi

if [ "$(id -u)" != "0" ]; then
    echo -e "\033[33m"
    echo "This script must be ran using sudo or as root."
    echo -e "\033[37m"
    exit 1
fi

if [ -f /boot/dutchradar-config.txt ]; then
    echo --------
    echo "You are using the DutchRadar.nl image, the feed setup script does not need to be installed."
    echo --------
    exit 1
fi

function aptInstall() {
    if ! apt install -y --no-install-recommends --no-install-suggests "$@"; then
        apt update
        if ! apt install -y --no-install-recommends --no-install-suggests "$@"; then
            apt clean -y || true
            apt --fix-broken install -y || true
            apt install --no-install-recommends --no-install-suggests -y "$@"
        fi
    fi
}


packages="git wget unzip curl build-essential python3-dev socat python3-venv ncurses-dev ncurses-bin uuid-runtime zlib1g-dev zlib1g"
if ! grep -E 'wheezy|jessie' /etc/os-release -qs; then
    packages+=" libzstd-dev libzstd1"
fi

if command -v apt &>/dev/null; then
    aptInstall $packages
    if ! command -v nc &>/dev/null; then
        aptInstall netcat-openbsd || true
    fi
elif command -v yum &>/dev/null; then
    yum install -y git curl socat python3-virtualenv python3-devel gcc make ncurses-devel nc uuid zlib-devel zlib libzstd-devel libzstd
elif command -v dnf &>/dev/null; then
    dnf install -y git curl socat python3-virtualenv python3-devel gcc make ncurses-devel nc uuid zlib-devel zlib libzstd-devel libzstd
fi

hash -r

function revision() {
    git rev-parse HEAD 2>/dev/null || echo "$RANDOM-$RANDOM"
}
function getGIT() {
    # getGIT $REPO $BRANCH $TARGET (directory)
    if [[ -z "$1" ]] || [[ -z "$2" ]] || [[ -z "$3" ]]; then echo "getGIT wrong usage, check your script or tell the author!" 1>&2; return 1; fi
    # local: a global TARGET here would hide a missing TARGET in /etc/default/dutchradar
    local REPO="$1" BRANCH="$2" TARGET="$3" tmp=/tmp/getGIT-tmp.$RANDOM.$RANDOM
    pushd .
    if cd "$TARGET" &>/dev/null && [[ $(git remote get-url origin) == "$REPO" ]] && git fetch --depth 1 origin "$BRANCH" && git reset --hard FETCH_HEAD; then popd && return 0; fi
    popd; if ! cd /tmp || ! rm -rf "$TARGET"; then return 1; fi
    if git clone --depth 1 --single-branch --branch "$2" "$1" "$3"; then return 0; fi
    if wget -O "$tmp" "${REPO%".git"}/archive/$BRANCH.zip" && unzip "$tmp" -d "$tmp.folder"; then
        if mv -fT "$tmp.folder/$(ls $tmp.folder)" "$TARGET"; then rm -rf "$tmp" "$tmp.folder"; return 0; fi
    fi
    rm -rf "$tmp" "$tmp.folder"; return 1
}

REPO="https://github.com/DutchRadar/Feed-client.git"
BRANCH="main"

IPATH=/usr/local/share/dutchradar
GIT="$IPATH/git"
mkdir -p $IPATH

LOGFILE="$IPATH/lastlog"
rm -f $LOGFILE
touch $LOGFILE

if [[ "$1" == "test" ]]; then
    cp -T -a ./ /tmp/ax_test
    GIT=/tmp/ax_test
else
    getGIT "$REPO" "$BRANCH" "$GIT" >> $LOGFILE
fi
cd "$GIT"

# Herstel /etc/default/dutchradar VOORDAT het bestand wordt ingelezen.
# Oudere versies van dit script kapten de TARGET-regel af tot
#   TARGET="--net-connector feed.dutchradar.nl,5001
# (zonder type en zonder afsluitende "). Daardoor faalde het inlezen van het
# bestand en stuurde dutchradar-feed geen data meer, alleen MLAT werkte nog.
if [[ -f /etc/default/dutchradar ]] && [[ ! -f /boot/dutchradar-config.txt ]]; then
    if grep -qs -e '^TARGET=' /etc/default/dutchradar \
        && ! grep -qs -e '^TARGET="--net-connector [^"]*,[a-z_]*"$' /etc/default/dutchradar; then
        cp /etc/default/dutchradar /etc/default/dutchradar.bak-target
        sed -i -e 's|^TARGET=.*|TARGET="--net-connector feed.dutchradar.nl,5001,beast_out"|' /etc/default/dutchradar
        echo "TARGET-regel in /etc/default/dutchradar hersteld (backup: /etc/default/dutchradar.bak-target)"
    fi
    # alleen host en poort aanpassen; het type (beast_out) en de afsluitende " blijven staan.
    # Staat hier (voor het inlezen en herstarten) zodat een gewijzigde poort direct actief wordt.
    sed -i -e 's|feed\.dutchradar\.nl,[0-9]\{1,5\}|feed.dutchradar.nl,5001|' /etc/default/dutchradar || true
    # Mode A/C doorgeven aan DutchRadar (de decoder moet daarvoor zelf ook --modeac hebben)
    if grep -qs -e '^NET_OPTIONS=".*"$' /etc/default/dutchradar \
        && ! grep -qs -e '^NET_OPTIONS=.*--modeac' /etc/default/dutchradar; then
        sed -i -e 's|^\(NET_OPTIONS=".*\)"$|\1 --modeac"|' /etc/default/dutchradar
    fi
    # MLAT-resultaten niet meer naar feed.dutchradar.nl:5002 sturen: de MLAT-server
    # levert ze zelf al aan DutchRadar. Alleen die ene --results wordt verwijderd.
    if grep -qs -E -e '^RESULTS[0-9]*=.*--results[[:space:]]+beast,connect,feed\.dutchradar\.nl:5002' /etc/default/dutchradar; then
        cp /etc/default/dutchradar /etc/default/dutchradar.bak-results
        sed -i -E -e '/^RESULTS[0-9]*=/{s/[[:space:]]*--results[[:space:]]+beast,connect,feed\.dutchradar\.nl:5002//g; s/^(RESULTS[0-9]*=")[[:space:]]+/\1/}' /etc/default/dutchradar
        echo "MLAT-resultaten naar poort 5002 verwijderd uit /etc/default/dutchradar (backup: /etc/default/dutchradar.bak-results)"
    fi
fi

if [ -f /boot/dutchradar-config.txt ]; then
    source /boot/dutchradar-config.txt
    source /boot/dutchradar-env
else
    source /etc/default/dutchradar
    if ! grep -qs -e UAT_INPUT /etc/default/dutchradar; then
        cat >> /etc/default/dutchradar <<"EOF"

# this is the source for 978 data, use port 30978 from dump978 --raw-port
# if you're not receiving 978, don't worry about it, not doing any harm!
UAT_INPUT="127.0.0.1:30978"
EOF
    fi
fi
if [[ -z $INPUT ]] || [[ -z $INPUT_TYPE ]] || [[ -z $USER ]] \
    || [[ -z $LATITUDE ]] || [[ -z $LONGITUDE ]] || [[ -z $ALTITUDE ]] \
    || [[ -z $MLATSERVER ]] || [[ -z $TARGET ]] || [[ -z $NET_OPTIONS ]]; then
    bash "$GIT/setup.sh"
    exit 0
fi


if [[ "$LATITUDE" == 0 ]] || [[ "$LONGITUDE" == 0 ]] || [[ "$USER" == 0 ]]; then
    MLAT_DISABLED=1
else
    MLAT_DISABLED=0
fi

cp "$GIT/uninstall.sh" "$IPATH"
cp "$GIT"/scripts/*.sh "$IPATH"
chmod 755 "$IPATH"/*.sh || true

UNAME=dutchradar
if ! id -u "${UNAME}" &>/dev/null
then
    # 2nd syntax is for fedora / centos
    adduser --system --home "$IPATH" --no-create-home --quiet "$UNAME" || adduser --system --home-dir "$IPATH" --no-create-home "$UNAME"
fi

echo 4
sleep 0.25

# BUILD AND CONFIGURE THE MLAT-CLIENT PACKAGE

progress=4
echo "Checking and installing prerequesites ..."

echo
bash "$IPATH/git/create-uuid.sh"

VENV=$IPATH/venv
if [[ -f /usr/local/share/dutchradar/venv/bin/python3.7 ]] && command -v python3.9 &>/dev/null;
then
    rm -rf "$VENV"
fi


MLAT_REPO="https://github.com/wiedehopf/mlat-client.git"
MLAT_BRANCH="master"
MLAT_VERSION="$(git ls-remote $MLAT_REPO $MLAT_BRANCH | cut -f1 || echo $RANDOM-$RANDOM )"
if [[ $REINSTALL != yes ]] && grep -e "$MLAT_VERSION" -qs $IPATH/mlat_version \
    && grep -qs -e '#!' "$VENV/bin/mlat-client" && { systemctl is-active dutchradar-mlat &>/dev/null || [[ "${MLAT_DISABLED}" == "1" ]]; }
then
    echo
    echo "mlat-client already installed, git hash:"
    cat $IPATH/mlat_version
    echo
else
    echo
    echo "Installing mlat-client to virtual environment"
    echo
    # Check if the mlat-client git repository already exists.

    MLAT_GIT="$IPATH/mlat-client-git"

    # getGIT $REPO $BRANCH $TARGET-DIR
    getGIT "$MLAT_REPO" "$MLAT_BRANCH" "$MLAT_GIT" &>> $LOGFILE

    cd "$MLAT_GIT"

    echo 34

    rm "$VENV-backup" -rf
    mv "$VENV" "$VENV-backup" -f &>/dev/null || true
    # the { a || b; } groups keep a failed step from being masked by a later ||
    if /usr/bin/python3 -m venv "$VENV" >> $LOGFILE \
        && echo 36 \
        && source "$VENV/bin/activate" >> $LOGFILE \
        && echo 37 \
        && { python3 -c "import setuptools" &>/dev/null || python3 -m pip install setuptools >> $LOGFILE; } \
        && echo 38 \
        && { python3 -c "import asyncore" &>/dev/null || python3 -m pip install pyasyncore >> $LOGFILE; } \
        && echo 39 \
        && python3 setup.py build >> $LOGFILE \
        && echo 40 \
        && python3 setup.py install >> $LOGFILE \
        && echo 46 \
    ; then
        revision > $IPATH/mlat_version || rm -f $IPATH/mlat_version
        echo 48
        rm "$VENV-backup" -rf
    else
        rm -f $IPATH/mlat_version
        rm "$VENV" -rf
        mv "$VENV-backup" "$VENV" &>/dev/null || true
        echo "--------------------"
        echo "Installing mlat-client failed, if there was an old version it has been restored."
        echo "Will continue installation to try and get at least the feed client working."
        echo "Please report this error to info@dutchradar.nl or via Telegram: https://t.me/DutchRadar"
        echo "--------------------"
    fi
fi

echo 50

# copy dutchradar-mlat service file
cp "$GIT"/scripts/dutchradar-mlat.service /lib/systemd/system

echo 60

if ls -l /etc/systemd/system/dutchradar-mlat.service 2>&1 | grep '/dev/null' &>/dev/null; then
    echo "--------------------"
    echo "CAUTION, dutchradar-mlat is masked and won't run!"
    echo "If this is unexpected for you, please report this issue"
    echo "--------------------"
    sleep 3
else
    if [[ "${MLAT_DISABLED}" == "1" ]]; then
        systemctl disable dutchradar-mlat || true
        systemctl stop dutchradar-mlat || true
    else
        # Enable dutchradar-mlat service
        systemctl enable dutchradar-mlat >> $LOGFILE || true
        # Start or restart dutchradar-mlat service
        systemctl restart dutchradar-mlat || true
    fi
fi

echo 70

# SETUP FEEDER TO SEND DUMP1090 DATA TO dutchradar.nl

READSB_REPO="https://github.com/wiedehopf/readsb.git"
READSB_BRANCH="stale"
if grep -E 'wheezy|jessie' /etc/os-release -qs; then
    READSB_BRANCH="jessie"
fi
READSB_VERSION="$(git ls-remote $READSB_REPO $READSB_BRANCH | cut -f1 || echo $RANDOM-$RANDOM )"
READSB_GIT="$IPATH/redutchradar-git"
READSB_BIN="$IPATH/feed-dutchradar"
if [[ $REINSTALL != yes ]] && grep -e "$READSB_VERSION" -qs $IPATH/readsb_version \
    && "$READSB_BIN" -V && systemctl is-active dutchradar-feed &>/dev/null
then
    echo
    echo "Feed client already installed, git hash:"
    cat $IPATH/readsb_version
    echo
else
    echo
    echo "Compiling / installing the readsb based feed client"
    echo

    #compile readsb
    echo 72

    # getGIT $REPO $BRANCH $TARGET-DIR
    getGIT "$READSB_REPO" "$READSB_BRANCH" "$READSB_GIT" &>> $LOGFILE

    cd "$READSB_GIT"

    echo 74

    make clean
    make -j2 AIRCRAFT_HASH_BITS=12 >> $LOGFILE
    echo 80
    rm -f "$READSB_BIN"
    cp readsb "$READSB_BIN"
    revision > $IPATH/readsb_version || rm -f $IPATH/readsb_version

    echo
fi

#end compile readsb

cp "$GIT"/scripts/dutchradar-feed.service /lib/systemd/system

echo 82

if ! ls -l /etc/systemd/system/dutchradar-feed.service 2>&1 | grep '/dev/null' &>/dev/null; then
    # Enable dutchradar-feed service
    systemctl enable dutchradar-feed >> $LOGFILE || true
    echo 92
    # Start or restart dutchradar-feed service
    systemctl restart dutchradar-feed || true
else
    echo "--------------------"
    echo "CAUTION, dutchradar-feed.service is masked and won't run!"
    echo "If this is unexpected for you, please report this issue"
    echo "--------------------"
    sleep 3
fi

echo 94

systemctl is-active dutchradar-feed &>/dev/null || {
    rm -f $IPATH/readsb_version
    echo "---------------------------------"
    journalctl -u dutchradar-feed | tail -n10
    echo "---------------------------------"
    echo "dutchradar-feed service couldn't be started, please report this error to info@dutchradar.nl or via Telegram: https://t.me/DutchRadar"
    echo "Try and copy as much of the output above and include it in your report, thank you!"
    echo "---------------------------------"
    exit 1
}

echo 96
[[ "${MLAT_DISABLED}" == "1" ]] || systemctl is-active dutchradar-mlat &>/dev/null || {
    rm -f $IPATH/mlat_version
    echo "---------------------------------"
    journalctl -u dutchradar-mlat | tail -n10
    echo "---------------------------------"
    echo "dutchradar-mlat service couldn't be started, please report this error to info@dutchradar.nl or via Telegram: https://t.me/DutchRadar"
    echo "Try and copy as much of the output above and include it in your report, thank you!"
    echo "---------------------------------"
    exit 1
}

# Remove old method of starting the feed scripts if present from rc.local
# Kill the old dutchradar.nl scripts in case they are still running from a previous install including spawned programs
# dutchradar-netcat_maint.sh is deliberately NOT in this list: that name is in use for a
# station's own socat feed, which must not be removed or killed.
for name in dutchradar-socat_maint.sh dutchradar-mlat_maint.sh; do
    if grep -qs -e "$name" /etc/rc.local; then
        sed -i -e "/$name/d" /etc/rc.local || true
    fi
    if PID="$(pgrep -f "$name" 2>/dev/null)" && PIDS="$PID $(pgrep -P $PID 2>/dev/null)"; then
        echo killing: $PIDS >> $LOGFILE 2>&1 || true
        kill -9 $PIDS >> $LOGFILE 2>&1 || true
    fi
done

# in case the mlat-client service using /etc/default/mlat-client as config is using dutchradar.nl as a host, disable the service
if grep -qs 'SERVER_HOSTPORT.*feed.dutchradar.nl' /etc/default/mlat-client &>/dev/null; then
    systemctl disable --now mlat-client >> $LOGFILE 2>&1 || true
fi

echo 100
echo "---------------------"
echo "---------------------"

## SETUP COMPLETE

ENDTEXT="
Thanks for choosing to share your data with DutchRadar.nl!

Your feed should be active within 5 minutes, you can confirm by running the following command and looking for the IP address 5.255.77.82
netstat -t -n | grep -E ':(5001|1090) '

Question? Issues?
Info@dutchradar.nl or Telegram: https://t.me/DutchRadar
"

INPUT_IP=$(echo $INPUT | cut -d: -f1)
INPUT_PORT=$(echo $INPUT | cut -d: -f2)

ENDTEXT2="
---------------------
No data available from IP $INPUT_IP on port $INPUT_PORT!
---------------------
"
if [ -f /etc/fr24feed.ini ] || [ -f /etc/rb24.ini ]; then
    ENDTEXT2+="
It looks like you are running FR24 or RB24
This means you will need to install a stand-alone decoder so data are avaible on port 30005!

If you have the SDR connected to this device, we recommend using this script to install and configure a stand-alone decoder:

https://github.com/wiedehopf/adsb-scripts/wiki/Automatic-installation-for-readsb
---------------------
"
else
    ENDTEXT2+="
If you have connected an SDR but not yet installed an ADS-B decoder for it,
we recommend this script:

https://github.com/wiedehopf/adsb-scripts/wiki/Automatic-installation-for-readsb
---------------------
"
fi

if ! timeout 5 nc -z "$INPUT_IP" "$INPUT_PORT" && command -v nc &>/dev/null; then
    #whiptail --title "dutchradar.nl Setup Script" --msgbox "$ENDTEXT2" 24 73
    echo -e "$ENDTEXT2"
else
    # Display the thank you message box.
    #whiptail --title "dutchradar.nl Setup Script" --msgbox "$ENDTEXT" 24 73
    echo -e "$ENDTEXT"
fi
