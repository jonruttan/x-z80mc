# x-z80mc

A [Z80 Membership Card](https://sunrise-ev.com/z80.htm) on
[x-lang](https://github.com/jonruttan/x-lang): Lee Hart's Z80 computer in
an Altoids tin, with Josh Bensadon's firmware and a front panel after the
Heathkit H8's. The card is real or emulated:

    x -l z80mc -- -D DEVICE [OPTIONS]      # a real card's console on the network
    x -l z80mc -- [OPTIONS] FIRMWARE       # an emulated card, in this process
    x -l z80mc -- -m IMAGE FILE...         # an SD card's image, for either

`-b` and `-l` mean the same in both: the card's baud rate, and the
address anything listening listens on.

## A real card

With `-D`, the card's serial console goes on the network: a page that
shows the card's output to anyone, and one telnet console that can type.

One process holds the serial port.

- **Watch**: `http://ADDRESS:8080/` is a page with no input. It opens a
  WebSocket and draws what the card sends on a terminal of 80 columns and 24
  rows, starting with the output kept for newcomers. Whatever a watcher
  sends is read and dropped.
- **Console**: `telnet ADDRESS 2323`, one connection at a time. Keys go to
  the card a byte a write, a byte's time on the line apart; the card loses a
  byte that follows another in the same write.

The port is opened by x-lib-serial's `Serial`: raw, 8 data bits, no
parity, one stop bit, no flow control, with HUPCL off so DTR and RTS stay
up when the bridge stops. Bytes the port cannot read are marked, not
dropped, for following the card's rate. A device under `/dev/serial/by-id/` keeps its name when it is
plugged in again.

### The page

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

### Following the card's speed

The card changes its own speed: a reset puts it back at its power-up rate,
and its monitor can set another. Give `-b` every rate the card uses, as
`-b 9600,57600`, and the bridge moves to the next when what it hears says it
is at the wrong one: a break on the line (the card is slower), or a run of
bytes most of which have the high bit set (the card is faster). What the
card prints is 7-bit text, so neither comes from a card at the port's own
rate. A binary file sent from the card can look like the second; give one
rate to `-b` for the length of such a transfer.

The console is told, and whatever was typed but not yet sent is dropped.

### Publishing the page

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

## An emulated card

With a firmware file and no `-D`, the card runs in this process.

The firmware is an Intel HEX file, as `ZMCV15.HEX` is published, or 32K of
bytes. None is kept here: the machine does nothing without it.

- **The console** is the terminal it is started from, or standard input
  and output when they are a pipe or a file.
- **The SIO board** is fitted with `-s IMAGE`, the image of a FAT16 card
  in its slot: the firmware then finds `Z80MC_GO.HEX` on the card and
  boots CP/M from the disk images beside it. `-S` fits the board with the
  slot empty.
- **The front panel** is a window with `-P`: SDL's, or a browser tab's
  where there is no SDL3 or with `-B`, whose address is printed. It shows
  the seven digits, the seven lamps under them and the keypad as the card
  lays it out (7 8 9 A, 4 5 6 B, 1 2 3 C, 0 F E D); a key is pressed by
  clicking its cap.
- **A terminal** on the serial line is under the panel in the window: 24
  rows of 80 columns, read as a VT100 reads them. Typing in the window
  goes to the machine, as at the terminal it was started from, which still
  works and shows the same text.

Without the SIO board the firmware reports `Hardware: 01 FP` and its
console is the bit-banged serial line; with it, `Hardware: 03 FP, SIO`,
and its console is the board's UART.

### CP/M

    x -l z80mc -- -m card.img CPMDISKS.TXT DISK-?.BIN Z80MC_GO.HEX
    x -l z80mc -- -s card.img ZMCV15.HEX

`-m` makes a card instead of running one: a 32 MB image, a master boot
record and one FAT16 partition, with the files named in its root
directory, which is the card the firmware's loader wants (`z80mc/card`). After `Press M for Monitor` and its dots the
loader lists the disks and boots to `a>`.

What CP/M writes goes to the image in memory, and back to the file when
the run ends; `-r` leaves the file alone.

From a pipe, `-a 'a>'` holds the input until the machine has printed
that, since the firmware takes a key typed during its own prompts as an
answer to them:

    printf 'dir b:\r' | x -l z80mc -- -z -a 'a>' -s card.img ZMCV15.HEX

Input is fed as a patient typist would type it, because CP/M keeps one
character typed while it is busy and drops the rest, and drops that one
at a warm boot: so the line after a command that ends in a warm boot,
as PIP does, can lose its first character. A test that must not waits
for each prompt itself, through `z80mc/machine`.

With `-W`, input reaches the UART at the line's rate instead, one byte a
frame, as from a real sender such as `sx`. The UART holds one byte: one
not read before the next comes is lost, and line status bit 1 says so
until it is read, as on the 8250. A program that reads the line too
slowly fails here as it does on the card.

### The console

A terminal is put in raw mode, so every key goes to the machine as typed.
Ctrl-P takes the next key as a command, from a terminal, in piped input or in
the window:

| | |
| --- | --- |
| `0` to `9`, `a` to `f` | press that key of the panel |
| Ctrl-R | reset the machine; RAM keeps what it holds |
| Ctrl-P | send a Ctrl-P |
| `q` | quit |

Presses read together are down together: Ctrl-P f Ctrl-P 0 is the card's
own reset. With no terminal, no window and no `-T`, the run ends once its
input has, when the machine has been quiet for a second.

The firmware waits two seconds after a cold start before it listens:
what is typed sooner is lost, as it is on the card.

### What is modelled

The Z80 is [x-lib-cpu](https://github.com/jonruttan/x-lib-cpu)'s, with the
card's one port compiled into it. Everything is timed in processor states:

- 32K of ROM and 32K of RAM; with the SIO board, 512K more in sixteen
  banks under the ROM, which a write there always reaches.
- The SIO board's latch at C0 to C7, its 8250 at C8 to CF, whose modem
  control register selects the bank, and an SDHC card in SPI mode clocked
  a bit at a time through the latch: CMD0, 8, 55, ACMD41, 58, 17, 24, 13.
  The UART has no clock: a byte is out at once.
- The port at 40: a write shows its segments in the next of eight columns
  and clears the timer's interrupt; a read answers the column, that
  column's keys, the timer's interrupt and serial in.
- The timer, which interrupts every 4096 states, 1.024 ms.
- Serial out sampled a bit and a half after its start bit and every bit
  after, 416 2/3 states apart, and serial in sent when the firmware has
  interrupts enabled, a frame's gap after the last byte, its start bit
  holding the interrupt line.
- Keys F and 0 together resetting the machine.

### How it is checked

Firmware v1.5 boots to its monitor: `Cold Start`, the version, `Hardware:
01 FP` and `Main Menu >` on the serial line, `COLD 00` on the display.
The monitor's commands answer over serial (`V`, `D 0000 001F`), and the
panel's keys answer on the display (`0` shows a register).

With the SIO board and a card made from the published SD files, the
firmware initialises the card, loads `Z80MC_GO.HEX`, and `Z80MC 61K CP/M
2.2` comes up at `a>`; `dir` lists both drives, and `pip b:t.txt=a:wm.hlp`
writes a file that is on the card's image afterwards.

    make check

runs the specs, which need no firmware and open no port or socket: each
emulated card's ROM is a program a few bytes long.

## Options

| Option | | Default |
| --- | --- | --- |
| `-D`, `--device PATH` | A real card: the serial device it is on | |
| `-b`, `--baud RATE[,RATE...]` | The card's baud rates: the one to start at, then any others a real card uses | 9600 |
| `-l`, `--listen ADDRESS` | The address to listen on, a dotted quad | 127.0.0.1 |
| `-w`, `--web-port PORT` | A real card: the watchers' page | 8080 |
| `-c`, `--console-port PORT` | A real card: the telnet console | 2323 |
| `-k`, `--keep BYTES` | A real card: how much output a new watcher is shown | 16384 |
| `-C`, `--hz HZ` | Emulated: the processor's clock, in states a second | 4000000 |
| `-s`, `--sd IMAGE` | Emulated: fit the SIO board, this card in its slot | no SIO board |
| `-S`, `--sio` | Emulated: fit the SIO board, its slot empty | |
| `-r`, `--read-only` | Emulated: leave the card's image file as it is | written back if changed |
| `-a`, `--after TEXT` | Emulated: read no input until the machine has sent TEXT | read at once |
| `-T`, `--run-ms MS` | Emulated: stop after this much of the machine's time | none |
| `-z`, `--turbo` | Emulated: run as fast as the host does | the machine's own speed |
| `-W`, `--wire` | Emulated: input at the line's rate, and lost when read too late | as a patient typist |
| `-P`, `--panel` | Emulated: the front panel and a terminal in a window | no window |
| `-B`, `--browser` | Emulated: the front panel and a terminal in a browser tab | |
| `-H`, `--hold MS` | Emulated: how long a pressed key is held | 300 |
| `-m`, `--make-card IMAGE` | Make a card's image from the files named, and exit | |
| `-V`, `--version` | Print the version and exit | |
| `-h`, `--help` | Print the help and exit | |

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

## Tools for the card's monitor

`rom/` holds `sdtools`, the SD card's files from the ROM's monitor, with
no CP/M: the start of what is to go into the firmware. The ROM reads the
card's files and writes none; `sdtools` writes the FAT and the root
directory itself.

    sd> ls                    the files and their sizes
    sd> hd FILE               the file in hex and as text
    sd> cp FILE NEW           a copy
    sd> mv FILE NEW           the file named again
    sd> rm FILE               the file gone
    sd> mk FILE SIZE|FILE     an empty CP/M disk, of SIZE bytes (8k is 8192)
                              or the size of the file named
    sd> rx FILE               the file received by XMODEM
    sd> sx FILE               the file sent by XMODEM
    sd> vi FILE               the file edited on the screen
    sd> fw FILE               the file, a firmware of up to 32K, run from
                              RAM bank 15 in place of the ROM
    sd> q                     back to the monitor

A file written goes on to the card whole or not at all: its directory
entry is written last, and a file it replaces keeps its clusters until
then. Writing a file that is there already replaces it, but `mk` and
`mv` refuse to.

`rx` takes blocks of 128 or 1024 bytes, with a CRC or a checksum, and
takes the ^Z padding off the last block; `sx` sends blocks of 128. From
the Mac, with the card on a USB serial port and lrzsz:

    sx FILE < /dev/cu.usbserial-X > /dev/cu.usbserial-X

`rx` reads a block's CRC before it works the CRC out: the UART holds one
byte, and the sum takes longer than the two bytes take to come.

`fw` tries a firmware without burning an EPROM. With the ROM at 0000, a
write to 0000-7FFF goes to the RAM bank port CC selects, so `fw` copies
the file into bank 15, clears the RAM signature, selects the bank and RAM,
and jumps to 0000 for a cold start. The firmware must be built to run
from that bank: z80mc's `roms/src/v15jr/v15jr-bank15.asm` is v15jr so
built. Run `fw` from the EPROM's monitor, and press M during the dots, or
the new firmware boots the card's loader. The reset button brings the
EPROM back.

`vi` holds the whole file in RAM, about 18K, on a VT100 of 24 rows of
80. It has the moves h j k l and the arrows, `0 ^ $ w b G` and `^F ^B`;
the changes `i a I A o O`, `x X r dd D J yy p P`; `/` and `n`; and
`:w :q :wq :x :q! ZZ`, `:N` to line N, `^G` for where the cursor is. A
count goes before `x dd yy j k p P`. There is no undo. A file whose lines
end CR LF is written back so. A failure while writing, a full card say,
leaves the text in the editor.

There are two builds of the one source:

- `sdtools.asm` is a program loaded into RAM at 8000, with its RAM after
  it. Save `sdtools.hex` on the card as `SDTOOLS.HEX` and load it from
  the monitor's SD menu: `S`, `L`, then the name. Or send it with the
  monitor's `H` and start it with `G8000`.
- `sdrom.asm` is the firmware's part: its code is in the ROM from 3700,
  past v1.5's own, which ends at 364D, and its RAM is at 8000. Its 7.4K
  leaves about 11K of the 32K ROM free. Its records go into the
  firmware's HEX file beside v1.5's, before the end record, and
  `G3700` from the monitor starts it.

Either build sets the card up itself, as `S` does. It finds the ROM's
card setup and sector write by their first bytes, since builds of v1.5
differ and neither routine is in the ROM's entry table.

    cd rom && asmx -e -w -C Z80 -o sdtools.hex sdtools.asm
    cd rom && asmx -e -w -C Z80 -o sdrom.hex sdrom.asm

`sdtools.inc` is the program, which both builds include; `rom.inc` holds
the ROM's entry table and variables, `fat.inc` the card's FAT, `con.inc`
the console, and `xmodem.inc` and `vi.inc` those commands.

## Install and test

    make install     # into <share>/bundles/z80mc, where `x -l` looks
    make check       # the spec suite; no spec opens a port or a socket

It needs the bundles `cpu` ([x-lib-cpu](https://github.com/jonruttan/x-lib-cpu)),
`gfx`, `vt` (x-lib-vt), `serial`
([x-lib-serial](https://github.com/jonruttan/x-lib-serial)) and `window`
([x-lib-window](https://github.com/jonruttan/x-lib-window)) installed beside it.

## Licence

MIT No Attribution (MIT-0).
