# x-z80mc

A [Z80 Membership Card](https://sunrise-ev.com/z80.htm)'s serial console on
the network, on [x-lang](https://github.com/jonruttan/x-lang): a page that
shows the card's output to anyone, and one telnet console that can type.

    x -l z80mc -- -D DEVICE [OPTIONS]

One process holds the serial port.

- **Watch**: `http://ADDRESS:8080/` is a page with no input. It opens a
  WebSocket and draws what the card sends on a terminal of 80 columns and 24
  rows, starting with the output kept for newcomers. Whatever a watcher
  sends is read and dropped.
- **Console**: `telnet ADDRESS 2323`, one connection at a time. Keys go to
  the card a byte a write, a byte's time on the line apart; the card loses a
  byte that follows another in the same write.

## The page

The page is a terminal, and the reader picks which: VT100 and ANSI, VT52
with the Heath H19's additions, or ADM-3A with TeleVideo's. Nothing in the
card's bytes says which its software was set up for, so the page keeps what
it was sent and draws it again when the choice changes. Lines that leave the
top of the screen are kept above it.

Beside the card's bytes the bridge sends its own state, which the page
shows: the rate the port is at, how many are watching, whether the console
is held, and how long the card has been quiet.

The reader can set the text's size (it fits the window unless told
otherwise) and colour, copy the screen, and download the session as text.

## Options

| Option | | Default |
| --- | --- | --- |
| `-D`, `--device PATH` | The serial device the card is on | none: it must be given |
| `-b`, `--baud RATE[,RATE...]` | The card's baud rates: the one to start at, then any others it uses | 9600 |
| `-l`, `--listen ADDRESS` | The address to listen on, a dotted quad | 127.0.0.1 |
| `-w`, `--web-port PORT` | The watchers' page | 8080 |
| `-c`, `--console-port PORT` | The telnet console | 2323 |
| `-k`, `--keep BYTES` | How much output a new watcher is shown | 16384 |
| `-V`, `--version` | Print the version and exit | |
| `-h`, `--help` | Print the help and exit | |

The port is opened raw: 8 data bits, no parity, one stop bit, no flow
control. A device under `/dev/serial/by-id/` keeps its name when it is
plugged in again.

## Following the card's speed

The card changes its own speed: a reset puts it back at its power-up rate,
and its monitor can set another. Give `-b` every rate the card uses, as
`-b 9600,57600`, and the bridge moves to the next when what it hears says it
is at the wrong one: a break on the line (the card is slower), or a run of
bytes most of which have the high bit set (the card is faster). What the
card prints is 7-bit text, so neither comes from a card at the port's own
rate. A binary file sent from the card can look like the second; give one
rate to `-b` for the length of such a transfer.

The console is told, and whatever was typed but not yet sent is dropped.

## Publishing the page

Both ports listen on one address. The console has no password: the address
is what keeps it private. Listen on an address only the machines that may
type can reach (a VPN's, say), and let a web server that can reach it too
proxy the page:

    location / {
        proxy_pass http://ADDRESS:8080;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 3m;
    }

The page opens its socket as `wss` when it was served over https. The
bridge pings each watcher every 30 seconds, so a proxy's idle timeout does
not close a quiet console. Never proxy the console's port.

## Programs for the card's CP/M

`cpm/` holds Z80 assembly for the card itself, for CP/M 2.2 on the ZMC
v1.5 ROM with the SD card loader `Z80MC_GO`. The sources are in the
dialect of the ASMX assembler, which the card's firmware is written in.

- `cd.asm`: show or change the SD card image a drive holds. `cd` lists
  the images on A: to D:; `cd b:disk-c` puts `DISK-C.BIN` on B:. The
  image's size picks its disk format from `CPMDISKS.TXT`, as the loader
  does at boot. It refuses a disk whose tables the BIOS has no room for,
  an image another drive holds, and A: without `/f` (a warm boot reads
  the system from A:).
- `sddisk.asm`: the images on the SD card. `sddisk` lists them with
  their sizes and the drives holding them; `sddisk dir disk-c` lists the
  files inside `DISK-C.BIN` without mounting it; `sddisk new games`
  makes `GAMES.BIN`, an empty disk the size of the default drive's. The
  ROM cannot make a file, so `new` writes the FAT and the directory entry
  itself, the entry last. It writes nothing unless its reckoning of the
  card finds the default drive's image where the ROM finds it.

- `ramdisk.asm`: drive E:, a disk in the SIO board's RAM banks: every
  bank that answers but CP/M's, 478K when all sixteen are fitted.
  `ramdisk` puts E: in; run again after a reset, it finds the disk where
  it was (the banks keep their contents until power off). `ramdisk
  format` empties it. Its driver sits in the memory the 10 Dec 2018
  loader leaves free between the BIOS and the loader, so it refuses any
  other loader.
- `panel.asm`: the front panel's display follows CP/M's disks while it
  runs. `panel` puts a small driver in; then key 1 shows the drive,
  track and sector of the last disk call, key 2 the sectors read, key 3
  the sectors written, key 8 the time since the driver went in, key C the
  SD card sector in the ROM's buffer. Lamp x2 lights on a read, x3 on a
  write, x4 while a changed sector waits to be written to the card. The
  ROM's own keys work as before. The driver sits in the 10 Dec 2018
  loader's boot menu, after its banner, so `panel` and `ramdisk` go in
  in either order; a reset takes it out. The ROM routines it goes on to
  are read from the card's ROM, since builds of v1.5 differ.
- `panelgo.asm`: the same driver put in at every boot. It is not a
  whole loader but a patch to the 10 Dec 2018 one: the loader's HEX but
  its end record, then `panelgo.hex`, then the end record, is a loader
  that puts the driver in when its menu starts CP/M (the C key or the
  auto boot). If the driver cannot go in, it says why and CP/M starts
  without it. Saved on the SD card under another name, it is tried from
  the ROM's SD menu by name while `Z80MC_GO.HEX` still boots as before.

The driver's code is in `panel.inc`, which both include.

`zmc.inc` holds the ROM's addresses and the programs' work area, and
`zmclib.inc` the routines they share; both are included.

## Install and test

    make install     # into <share>/bundles/z80mc, where `x -l` looks
    make test        # the spec suite; no spec opens a port or a socket

## Licence

MIT No Attribution (MIT-0).
