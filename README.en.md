<p align="center"><img src="docs/imagens/logo.svg" width="96" alt=""></p>

<h1 align="center">xiaofang-free</h1>

<p align="center">Free firmware for the first-generation XiaoFang camera. Runs from the microSD card, no cloud, with RTSP and a new settings page.</p>

<p align="center"><a href="../../releases/latest"><b>Download the latest version</b></a>&nbsp;&nbsp;&nbsp;<a href="INSTALL.md">Installation guide</a>&nbsp;&nbsp;&nbsp;<a href="README.md">Português</a></p>

![Camera page: Status](docs/imagens/status-en.png)

## What it does

- RTSP video with user and password: `rtsp://<address>/high` (1920x1080) and `/low` (960x540 or 480x270), with audio.
- Page over HTTPS, with the camera's own certificate to install on the computer and the phone.
- Its own page with login: image, night vision, lights, Wi-Fi, fixed or DHCP network, proxy, time zone and time server.
- Motion notice from the chip's detector, to an ntfy on the home network and to a Home Assistant webhook.
- Recording to the card in 5-minute MP4 pieces: always, by schedule or on motion, with days to keep and free space chosen on the page.
- Works with Frigate, Home Assistant and other recorders over RTSP, alongside recording to the card.
- Updates from the page with the release `.tar` file.
- Page in English and Portuguese, chosen in System.
- Optional SSH, off by default.
- Writes nothing to the camera's memory: without the card, it goes back to normal.

## Which camera

Only the first-generation XiaoFang (iSC5, small white square box), with firmware 3.0.3.56 or older. The XiaoFang 1S, almost identical outside, does not work.

With newer firmware, the camera does not run the card: downgrade to 3.0.3.56 first. The download link and the steps are in [Downgrade the firmware](INSTALL.md#downgrade-the-firmware-to-303056).

## Install

1. Use a microSD card up to 32 GB, formatted as FAT32, with a single partition.
2. Download `xiaofang-free-X.Y.Z.zip` from the [latest release](../../releases/latest) and copy its contents to the root of the card.
3. Fill in `wifi.txt` with the name and password of the 2.4 GHz network. In `IP=`, optional, put the address the camera should use (for example `192.168.1.50`): then you already know where to open the page. Empty, the router picks one.
4. Put the card in the camera and plug it in. With a steady blue light, open `http://<address>` and create the user and password.

The full step by step, with the lights, the firmware downgrade and common problems, is in [INSTALL.md](INSTALL.md).

## Screens

| Image | Wi-Fi | System |
|---|---|---|
| ![Image](docs/imagens/imagem-en.png) | ![Wi-Fi](docs/imagens/wifi-en.png) | ![System](docs/imagens/sistema-en.png) |

| Motion | Recording |
|---|---|
| ![Motion](docs/imagens/movimento-en.png) | ![Recording](docs/imagens/gravacao-en.png) |

## Security

The camera's Linux is old and cannot be replaced. Put the camera on a separate network, block its internet access and never forward a camera port to the outside. To report a vulnerability, see [SECURITY.md](SECURITY.md).

## Build from source

On Linux (or WSL), with the Bootlin ARM toolchain (armv5-eabi, uClibc):

```
bash tools/build.sh
```

The zip and tar come out in `dist/`.

## License

MIT. This project is not affiliated with Xiaomi, and its original firmware is not here.
