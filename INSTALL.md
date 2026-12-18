# xiaofang-free: installation

Free firmware for the first-generation XiaoFang camera. It runs from the memory card and writes nothing to the camera's memory: without the card, it goes back to normal.

## What you need

- A first-generation XiaoFang (iSC5, small white square box). The XiaoFang 1S, almost identical outside, does not work.
- Camera firmware 3.0.3.56 or older. Newer ones do not run the card (see "Downgrade the firmware").
- A microSD card up to 32 GB.
- A 2.4 GHz Wi-Fi network, open or WPA.
- A computer to prepare the card.

## Install from scratch

1. **Turn the camera off** (unplug it) and take the card out.
2. **Use a card formatted as FAT32, with a single partition.**
3. **Download** `xiaofang-free-X.Y.Z.zip` from the latest release and, if you want, check its hash in `SHA256SUMS`:
   ```
   Get-FileHash $HOME\Downloads\xiaofang-free-X.Y.Z.zip
   ```
4. **Extract the zip and copy what is inside to the root of the card.** Windows "Extract all" creates a folder named
   after the zip: its contents go to the card. The root must hold only `snx_autorun.sh`, `wifi.txt` and the
   `xiaofang` folder.
5. **Set up the Wi-Fi:** open `wifi.txt` on the card in Notepad and fill in:
   ```
   SSID=network name
   PASSWORD=network password
   IP=
   ```
   The password has 8 to 63 characters (empty for an open network). The name and password cannot contain `"` or `\`.
   `IP=` is optional: empty, the router gives the address; with an address (for example `IP=192.168.1.50`), the camera
   uses it, with gateway and DNS at `.1` of the same network. Later, address and network change on the page (Wi-Fi, Network).
   Save. Once read, `wifi.txt` disappears from the card.
6. **Eject the card** in Windows, put it in the unplugged camera and plug it in.
7. **Watch the light:**

   | Light | Meaning |
   |---|---|
   | Steady orange, first seconds | The camera is starting |
   | Blinking orange | xiaofang-free is starting |
   | Blinking blue | Connecting to Wi-Fi |
   | Steady blue | Connected. Usually less than 1 minute after power on |
   | Steady orange, after blinking | Not connected: `wifi.txt` is missing or the name or password is wrong |

8. **Find the camera's address:** after steady blue, it writes `endereco.txt` to the root of the card. Unplug the
   camera, read the file on the computer and put the card back. Or look at the router's device list.
   Open `http://<address>` in the browser.
9. **On first access, create the user and password.** They open the page and the video.
   Once the password exists, the camera offers **HTTPS**, which encrypts the connection. The first time, the browser warns
   "Not secure", because the certificate is the camera's own: choose Advanced and continue, or install the certificate
   (System, HTTPS certificate). Without HTTPS, anyone on the same network can read what goes by. You can change it later in
   **System**, **HTTPS**.

## Update

In **System**, **Update**, **Choose file**, pick the `xiaofang-free-X.Y.Z.tar` of the new version. The camera checks
the package, installs it and restarts. Settings, password and Wi-Fi are kept. The version number shows in System
and at the bottom of the menu.

## Language

The page follows the browser's language (Portuguese or English). To choose, go to **System**, **Language**.

## Downgrade the firmware to 3.0.3.56

Only if the light never leaves the camera's orange and the page does not open: the firmware is too new. **This is the
risky step:** if power fails in the middle, the camera may not start again.

1. Download firmware 3.0.3.56 (`firmware-3.0.3.56_upd_isa.camera.isc5.bin.extracted.7z`): https://mega.nz/file/xKIUXa7R#Jh-3UW9UTJEnebLN5MfTJof-2Q5OyvaKPqdatvk6YeM
   Check the hash before using it. If it differs, do not use it:
   ```
   Get-FileHash $HOME\Downloads\firmware-3.0.3.56_upd_isa.camera.isc5.bin.extracted.7z
   ```
   It must be `5C309884FD92A8FC2D532601AA9F89F8C3BCDB120AA476F783B9B21371C2120F`. Windows 11 opens `.7z`
   (right click, **Extract all**); on older versions, use 7-Zip.
2. Use a card formatted as FAT32, with a single partition.
3. In Explorer, turn on **View**, **Show**, **File name extensions**. Without it, the renamed file becomes
   `FIRMWARE_660R.bin.elf` without you noticing.
4. Extract and copy the loose files to the root of the card, without the folder. Rename `0.elf` to
   `FIRMWARE_660R.bin`.
5. With the camera unplugged, insert the card. Hold the **SETUP** button, plug it in and keep holding for about 15 seconds.
6. The light turns steady yellow, then alternates yellow and blue. **Do not unplug it.** The camera restarts by itself.
   If it takes more than 5 minutes, unplug and plug it in again.
7. Done. Go back to "Install from scratch". Do not accept firmware updates from the Xiaomi app: they undo this.

## Video

On the page, in Status, are the two addresses to copy:

- `rtsp://<address>/high`: 1920x1080
- `rtsp://<address>/low`: 960x540 or 480x270

Use the same user and password as the page (VLC, Frigate and others).

## Motion notice

In **Motion**, turn on **Motion detection**, pick the sensitivity and put in **Send to** the address of an
[ntfy](https://ntfy.sh) topic on the home network, for example `http://192.168.1.3/camera`. The camera has no HTTPS:
ntfy.sh on the internet does not work from it, only an ntfy installed on a computer at home. After a notice, it waits
1 minute before the next one. **Test notice** sends one right away.

For Home Assistant, create an automation with the **Webhook** trigger, allow the GET method and put its address in
**Home Assistant**, for example `http://192.168.1.3:8123/api/webhook/camera-room`. Both notices can be on together.
To record on a server (Frigate and other NVRs), see `docs/NVR-E-FRIGATE.md`: they pull the video from the camera
and work alongside recording to the card.

## Recording to the card

In **Recording**, pick when to record: **Always**, **By schedule** (from X to Y, also across midnight) or
**On motion** (until 30 seconds after the last one). **Quality** High records at 1920x1080, Low at the light
stream's size. The camera writes 5-minute MP4 pieces to the card's `recordings` folder. In **Keep until**, pick how many
days to hold them (or until the card fills); in **Leave free**, how much of the card stays empty. Past that, it
removes the oldest. The page's list shows the newest 10, filters by day and hour and downloads each piece. Recording is video only, without sound. A piece being
written during a power cut is lost; the earlier ones stay.

## Page settings

- **Video:** light stream size and microphone (Medium, Low, High or Off). A camera near the device playing its sound
  gives an echo that grows into a howl (feedback): use headphones or move them apart.
- **Image:** brightness, contrast, saturation, sharpness, mirror, flip and date and time on the video.
- **Night vision and lights:** automatic, on or off.
- **Wi-Fi:** scan networks, change network and camera name.
- **Network:** DHCP or fixed address (address, mask, gateway and DNS) and proxy.
- **Date and time:** time zone and time server.
- **System:** language, SSH, version, update, restart, log and About.

### SSH

Off by default. In System, set the password and turn it on. Log in with `ssh root@<address>`. The password is kept only on the card and in memory.
To log in with a key, put the public keys in `xiaofang/ssh/authorized_keys` on the card and restart.

## Security

The camera's Linux is old (kernel 2.6.35) and cannot be replaced. Put the camera on a guest or separate network, block its internet access on the router and never forward a camera port to the outside.

## Problems

- **The camera does not join the Wi-Fi:** open `xiaofang/boot.log` from the card on the computer. Check `wifi.txt` and put it back.
- **Wrong fixed address and the camera is gone:** take the card out, delete the lines starting with `NET_` in `xiaofang/config.txt` and put the card back.
- **Forgot the password:** take the card out, delete the `USER=` and `HA1=` lines in `xiaofang/config.txt` and put it back. The page asks for a new password.
- **Nothing happens:** the camera firmware may be too new. See "Downgrade the firmware".
- **NVR or Frigate:** see `docs/NVR-E-FRIGATE.md` (in Portuguese; the RTSP addresses above are all you need).

## Uninstall

Unplug the camera and take the card out. It goes back to factory state.
