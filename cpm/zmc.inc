; zmc.inc -- the Z80 Membership Card as a CP/M program sees it: CP/M's
; page zero, the ZMC v1.5 ROM's entry table and variables, and the work
; area these programs keep above the ROM's window.
;
; The ROM sits over 0000-7FFF while one of its routines runs, so what it
; is handed (the stack, a file block, a number) is kept at 8000 and up.

BDOS		EQU	0005H
FCB1		EQU	005CH		;the first argument, as the CCP parsed it
FCB2		EQU	006CH		;the second

; The ROM's entry table.
VASC2BIN	EQU	00AAH		;(DE) = two hex digits at HL; CY when not hex
VSD_OPEN	EQU	00E3H		;open the file block at FCB_PTR; Z when not found
VDISK_READ	EQU	00ECH		;sector LOGICAL_SEC of the file at FCB_PTR
VSD_READ_SEC	EQU	00EFH		;card sector BCDE
VLINE_INPUT	EQU	00F2H		;HL = the file's next line; NZ at its end

; The ROM's variables.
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
RRSTATE		EQU	0FFD9H		;what the interrupt routine maps back
RAMROM		EQU	0C1H		;latch bit: 0 = ROM, 1 = RAM

; An SD file block: 32 bytes, never across a page.
SB_NAME		EQU	1
SB_SIZE		EQU	28
SB_LEN		EQU	32
NDRIVES		EQU	4

; Above the ROM's window.
HSHIM		EQU	8000H		;the copy of SHIM
HCFG		EQU	8100H		;file block for CPMDISKS.TXT
HX32		EQU	8120H		;a size read from it
HDPB		EQU	8130H		;the parameters read from it
HIMG		EQU	8140H		;file block for an image no drive holds
HSTACK		EQU	8400H
