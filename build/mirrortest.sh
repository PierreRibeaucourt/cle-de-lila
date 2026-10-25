#!/bin/bash
# Measure download speed of a 50 MB range of the ISO from several official mirrors.
F=26.04/ubuntu-26.04.1-desktop-amd64.iso
for m in https://releases.ubuntu.com \
         https://ubuntu.mirrors.ovh.net/ubuntu-releases \
         https://mirror.ubuntu.ikoula.com \
         http://ftp.free.fr/mirrors/ftp.ubuntu.com/releases \
         https://mirrors.ircam.fr/pub/ubuntu/releases \
         https://ftp.belnet.be/ubuntu.com/ubuntu/releases; do
  s=$(curl -s -o /dev/null -r 100000000-149999999 --max-time 20 -w '%{http_code} %{speed_download}' "$m/$F")
  echo "$m -> $s"
done
