# DutchRadar.nl Feed Client

- These scripts aid in setting up your current ADS-B receiver to feed [dutchradar.nl](https://dutchradar.nl)
- They will not disrupt any existing feed clients already present

## 1: Find coordinates / elevation:

<https://www.freemaptools.com/elevation-finder.htm>

## 2: Install the dutchradar feed client

```
curl -L -o /tmp/dutchradarfeed.sh https://raw.githubusercontent.com/DutchRadar/Feed-client/main/install.sh
sudo bash /tmp/dutchradarfeed.sh
```

## 3: Check if your feed is working

That one's easy! Just go to <https://dutchradar.nl/sync/0A/> and you should show as receiver.
This only work if Mlat connection is active. 

Want to make sure? You can get into looking at your connections..

The feed and MLAT IP for dutchradar.nl is currently 5.255.77.82

```
$ host feed.dutchradar.nl
feed.dutchradar.nl has address 5.255.77.82
$ host mlat.dutchradar.nl
mlat.dutchradar.nl has address 5.255.77.82
```

The feed client uses two connections:

- 5001: ADS-B (Beast) data from `dutchradar-feed`
- 1090: MLAT client connection from `dutchradar-mlat` (the MLAT server delivers the MLAT results to DutchRadar itself)

Expected Output:
```
$ netstat -t -n | grep -E ':(5001|1090) '
tcp        0    410 192.168.1.10:47332     5.255.77.82:5001       ESTABLISHED
tcp        0    182 192.168.1.10:43530     5.255.77.82:1090       ESTABLISHED
```

### Update the feed client without reconfiguring

```
curl -L -o /tmp/Dutchradarupdate.sh https://raw.githubusercontent.com/DutchRadar/Feed-client/main/update.sh
sudo bash /tmp/Dutchradarupdate.sh
```


### If you encounter issues, please do a reboot and then send these logs to info@dutchradar.nl or via [Telegram](https://t.me/DutchRadar) (last 20 lines for each is sufficient):

```
sudo journalctl -u dutchradar-feed --no-pager
sudo journalctl -u dutchradar-mlat --no-pager
```


### Display the configuration

```
cat /etc/default/dutchradar
```

### Changing the configuration

This is the same as the initial installation.
If the client is up to date it should not take as long as the original installation,
otherwise this will also update the client which will take a moment.

```
curl -L -o /tmp/Dutchradarfeed.sh https://raw.githubusercontent.com/DutchRadar/Feed-client/main/install.sh
sudo bash /tmp/Dutchradarfeed.sh
```

### Disable / Enable dutchradar.nl MLAT-results in your main decoder interface (readsb / dump1090-fa)

This only changes what is shown in your own decoder; DutchRadar gets the MLAT results from its MLAT server either way.

- Disable:

```
sudo sed --follow-symlinks -i -e 's/^RESULTS=.*/RESULTS=""/' /etc/default/dutchradar
sudo systemctl restart dutchradar-mlat
```
- Enable:

```
sudo sed --follow-symlinks -i -e 's/^RESULTS=.*/RESULTS="--results beast,connect,127.0.0.1:30104"/' /etc/default/dutchradar
sudo systemctl restart dutchradar-mlat
```

### Mode A/C (squawk / altitude) in your decoder

Mode A/C are the older, simpler transponder replies:

- Mode A: the 4-digit squawk code (for example 7000)
- Mode C: the altitude of the aircraft

They contain no aircraft identification (ICAO address) and no position, but they are also sent by
aircraft without ADS-B or Mode S, such as older light aircraft. This gives DutchRadar a more
complete picture of the air traffic. Enabling it uses a little more CPU and network data; your
ADS-B data itself is not changed.

The feed client forwards Mode A/C, but only if your decoder (readsb or dump1090-fa) decodes it.
During installation you are asked whether `--modeac` should be enabled in your decoder.
An update does not ask this; on an existing installation, or to do it later, run:

```
sudo bash /usr/local/share/dutchradar/enable-modeac-decoder.sh
```

The script makes a backup of `/etc/default/readsb` or `/etc/default/dump1090-fa`, adds `--modeac`
once and restarts the decoder. Other feeders reading port 30005 will then receive Mode A/C as well.

### Restart

```
sudo systemctl restart dutchradar-feed
sudo systemctl restart dutchradar-mlat
```


### Systemd Status

```
sudo systemctl status dutchradar-mlat
sudo systemctl status dutchradar-feed
```


### Removal / disabling the services:

```
sudo bash /usr/local/share/dutchradar/uninstall.sh
```

If the above doesn't work, you may be using an old version that didn't have the uninstall script, just disable the services and the scripts won't run anymore:

```
sudo systemctl disable --now dutchradar-feed
sudo systemctl disable --now dutchradar-mlat
```
