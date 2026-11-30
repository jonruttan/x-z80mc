; rom.inc -- the ZMC v1.5 ROM as a program run from its monitor sees it:
; the entry table, and the variables its SD card routines keep.
;
; Builds of v1.5 differ (the card's runs 2 bytes past the published one
; from 0C91 on), so only the entry table is called; a routine it lacks is
; found by its bytes.  The variables are where every build keeps them.

; The entry table.
VMAIN_MENU	EQU	0042H		;back to the monitor
VPUT_CHAR	EQU	0045H		;A out; every register kept
VIN_CHAR	EQU	0051H		;A in, or CY when none waits
VTIMED_GETCHAR	EQU	0054H		;A in, CY at the time out; A = its length
VPRINT		EQU	0057H		;the text at HL up to a 0; HL past it
VPUT_BYTE	EQU	0071H		;A as two hex digits
VPUT_NEW_LINE	EQU	0080H
VSD_OPEN	EQU	00E3H		;open the file block at FCB_PTR; Z when not found
VDISK_READ	EQU	00ECH		;sector LOGICAL_SEC of the file at FCB_PTR
VSD_READ_SEC	EQU	00EFH		;card sector BCDE into the buffer; NZ when it failed

; The variables.
SD_RAM_BUFFER	EQU	0FC00H		;the one sector buffer, 512 bytes
FCB_PTR		EQU	0FF08H
VIEW_FLAGS	EQU	0FF0CH		;0: an open prints nothing
LOGICAL_SEC	EQU	0FF0DH
DIRTY_DATA	EQU	0FF0FH		;FF: the buffer is written before the next read
SD_PART_BASE	EQU	0FF17H		;the partition's first sector
SEC_PER_CLUS	EQU	0FF21H
FAT_COPIES	EQU	0FF24H
ROOTDIR_SIZE	EQU	0FF25H		;entries
FILESYS_SEC	EQU	0FF27H		;the partition's sectors
SEC_PER_FAT	EQU	0FF2FH
FAT1START	EQU	0FF31H
DIR_SECTOR	EQU	0FF35H
DATASTART	EQU	0FF39H		;cluster 2's first sector
SEC_PTR		EQU	0FF3DH		;the card sector in the buffer
RAMSIG		EQU	0FF78H		;8 bytes: RAM set up, so a reset is a warm start
RRSTATE		EQU	0FFD9H		;what the interrupt routine maps back
RAMROM		EQU	0C1H		;latch bit: 0 = ROM at 0000, 1 = RAM
ACE_OUT		EQU	0CCH		;the 8250's modem control: its low four
					;bits the RAM bank 0000-7FFF writes go to

; A file block: 32 bytes, never across a page.
SB_NAME		EQU	1
SB_SIZE		EQU	28

; The monitor's RAM: from here to the ROM's own at FA00.
RAM_FREE	EQU	8000H
RAM_TOP		EQU	0FA00H

; The ROM is 0000 to 7FFF.  The published v1.5's bytes end at 364D, the
; card's build 2 bytes later; the next page is free from here to 7FFF.
ROM_FREE	EQU	3700H
