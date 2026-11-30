; sdtools -- the SD card's files, from the ZMC v1.5 ROM's monitor.
;
;	ls			the files, their sizes
;	hd FILE			the file's bytes, in hex and as text
;	cp FILE NEW		a copy of the file
;	mv FILE NEW		the file named again
;	rm FILE			the file gone
;	mk FILE SIZE		an empty CP/M disk: SIZE bytes (a K after
;				it for 1024s) or the size of the file named
;	rx FILE			the file, received by XMODEM
;	sx FILE			the file, sent by XMODEM
;	vi FILE			the file edited on the screen
;	fw FILE			the file, a firmware of up to 32K, run from
;				RAM bank 15 in place of the ROM
;	q			back to the monitor
;
; The ROM reads the card's files and writes none: these write the FAT and
; the root directory themselves, through the ROM's sector buffer.  A file
; written goes on to the card whole or not at all: its directory entry
; is written last, and a file it replaces keeps its clusters until then.
;
; Two builds, by INROM, which the file including this one sets.
; sdtools.asm (INROM 0): a program loaded at 8000 as a HEX file (the
; monitor's H, or by name from its SD menu) and started with G 8000, its
; RAM after it.  sdrom.asm (INROM 1): the code at ROM_FREE, in the ROM
; past v1.5's own, and its RAM at 8000; started with G and that address.
; Either way it sets the card up itself, as the ROM's S does.

		INCLUDE	rom.inc

LINELEN		EQU	64
NARGS		EQU	4

		IF	INROM
		ORG	ROM_FREE
		ELSE
		ORG	RAM_FREE
		ENDIF

START:		LD	SP,STACK
		XOR	A		;the ROM at 0000: the SD menu runs a file
		LD	(RRSTATE),A	;with RAM there
		OUT	(RAMROM),A
		LD	(WACTIVE),A
		LD	H,A
		LD	L,A
		LD	(FAILTO),HL
		CALL	SAY
		DB	CR,LF,"sdtools: the SD card",CR,LF,0
		CALL	FINDROM
		LD	HL,MNOINIT
		JP	C,QUIT1
		CALL	DOINIT
		LD	HL,MNOCARD
		JP	NZ,QUIT1
		XOR	A
		LD	(VIEW_FLAGS),A	;the ROM's opens print nothing
		CALL	CRLF
		CALL	FATSETUP

PROMPT:		LD	SP,STACK
		CALL	SAY
		DB	"sd> ",0
		CALL	GETLINE
		CALL	SPLIT
		LD	A,(ARGC)
		OR	A
		JR	Z,PROMPT
		XOR	A
		CALL	ARG
		LD	DE,CMDS
PROMPT1:	LD	A,(DE)
		OR	A
		JR	Z,PROMPT3
		PUSH	HL
		CALL	SAME
		POP	HL
		JR	Z,PROMPT2
PROMPT4:	LD	A,(DE)		;past this one's name
		INC	DE
		OR	A
		JR	NZ,PROMPT4
		INC	DE		;its usage
		INC	DE
		INC	DE		;its routine
		INC	DE
		JR	PROMPT1
PROMPT2:	INC	DE
		EX	DE,HL
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		INC	HL
		LD	(USAGE),DE
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		EX	DE,HL
		LD	DE,PROMPT
		PUSH	DE
		JP	(HL)
PROMPT3:	LD	HL,MWHAT
		JP	FAIL

; The commands: a name, its usage, its routine.
CMDS:		DB	"ls",0
		DW	ULS,DO_LS
		DB	"hd",0
		DW	UHD,DO_HD
		DB	"cp",0
		DW	UCP,DO_CP
		DB	"mv",0
		DW	UMV,DO_MV
		DB	"rm",0
		DW	URM,DO_RM
		DB	"mk",0
		DW	UMK,DO_MK
		DB	"rx",0
		DW	URX,DO_RX
		DB	"sx",0
		DW	USX,DO_SX
		DB	"vi",0
		DW	UVI,DO_VI
		DB	"fw",0
		DW	UFW,DO_FW
		DB	"q",0
		DW	UQ,QUIT
		DB	"?",0
		DW	UHELP,HELP
		DB	0

ULS:		DB	"ls",0
UHD:		DB	"hd FILE",0
UCP:		DB	"cp FILE NEW",0
UMV:		DB	"mv FILE NEW",0
URM:		DB	"rm FILE",0
UMK:		DB	"mk FILE SIZE|FILE",0
URX:		DB	"rx FILE",0
USX:		DB	"sx FILE",0
UVI:		DB	"vi FILE",0
UFW:		DB	"fw FILE",0
UQ:		DB	"q",0
UHELP:		DB	"?",0

; A failure: what was being written goes back, and the reason is printed
; at the prompt; or, while FAILTO is set, handed in DE to it, the stack
; as it was at FAILSP.
FAIL:		PUSH	HL
		CALL	WABORT
		POP	HL
		LD	DE,(FAILTO)
		LD	A,D
		OR	E
		JR	Z,FAIL1
		LD	SP,(FAILSP)
		EX	DE,HL
		JP	(HL)		;HL = the routine, DE = the reason
FAIL1:		PUSH	HL
		CALL	SAY
		DB	"sd: ",0
		POP	HL
		CALL	PUTS
		CALL	CRLF
		JP	PROMPT

HELP:		LD	HL,CMDS
HELP1:		LD	A,(HL)
		OR	A
		RET	Z
HELP2:		LD	A,(HL)		;past the name
		INC	HL
		OR	A
		JR	NZ,HELP2
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		INC	HL
		INC	HL
		INC	HL
		PUSH	HL
		EX	DE,HL
		LD	A,(HL)
		CP	'?'
		CALL	NZ,PUTS
		CALL	NZ,CRLF
		POP	HL
		JR	HELP1

QUIT:		CALL	FLUSH
		LD	HL,MBYE
QUIT1:		CALL	PUTS
		CALL	CRLF
		JP	VMAIN_MENU

; ---------------------------------------------------------------------
; Two of the ROM's routines are not in its entry table, and builds of
; v1.5 put them in different places: each is found by its bytes.
;
;	INIT_FAT	the card's setup: LD HL,FAT_CLEAR / LD B,FAT_CLR_LEN / CALL
;	SD_WRITE_SEC	the buffer to card sector BCDE: XOR A / OUT (GREEN_LED),A /
;			CALL SET_PARAM / LD A,24 (write a sector) / CALL

FINDROM:	LD	HL,0100H
		LD	DE,INITPAT
		LD	B,INITPATL
		CALL	FINDPAT
		RET	C
		LD	(INITAT),HL
		LD	HL,0100H
FINDR1:		LD	DE,WRPAT
		LD	B,WRPATL
		CALL	FINDPAT
		RET	C
		PUSH	HL
		LD	DE,6		;past the CALL SET_PARAM
		ADD	HL,DE
		LD	A,(HL)
		CP	3EH
		JR	NZ,FINDR2
		INC	HL
		LD	A,(HL)
		CP	24
		JR	NZ,FINDR2
		INC	HL
		LD	A,(HL)
		CP	0CDH
		JR	NZ,FINDR2
		POP	HL
		LD	(WRITEAT),HL
		OR	A
		RET
FINDR2:		POP	HL
		INC	HL
		JR	FINDR1

; HL = where the B bytes at DE are in the ROM, from HL on; CY when they
; are nowhere.
FINDPAT:	LD	(FPAT),DE
		LD	C,B
FINDP1:		LD	DE,(FPAT)
		LD	B,C
		PUSH	HL
FINDP2:		LD	A,(DE)
		CP	(HL)
		JR	NZ,FINDP3
		INC	HL
		INC	DE
		DJNZ	FINDP2
		POP	HL
		OR	A
		RET
FINDP3:		POP	HL
		INC	HL
		LD	A,H
		CP	80H
		JR	C,FINDP1
		SCF
		RET

INITPAT:	DB	21H,0AH,0FFH,06H,39H,0CDH
INITPATL	EQU	$-INITPAT
WRPAT:		DB	0AFH,0D3H,0C6H,0CDH
WRPATL		EQU	$-WRPAT

DOINIT:		LD	HL,(INITAT)
		JP	(HL)

; ---------------------------------------------------------------------
; ls

DO_LS:		CALL	DIRFIRST
DO_LS1:		RET	C
		LD	A,(HL)
		OR	A
		RET	Z		;the directory's end
		CALL	ISFILE
		JR	NZ,DO_LS3
		PUSH	HL
		CALL	PUTNAME
		NEG
		ADD	A,13
		LD	B,A
		CALL	SPACES
		POP	HL
		PUSH	HL
		LD	DE,11
		ADD	HL,DE
		LD	A,(HL)
		AND	10H
		JR	Z,DO_LS2
		CALL	SAY
		DB	"     <dir>",0
		JR	DO_LS4
DO_LS2:		LD	DE,28-11
		ADD	HL,DE
		LD	A,10
		CALL	PUTDEC
DO_LS4:		CALL	CRLF
		POP	HL
DO_LS3:		CALL	DIRNEXT
		JR	DO_LS1

; ---------------------------------------------------------------------
; hd FILE

DO_HD:		CALL	OPENARG1
		LD	HL,0
		LD	(OFFS),HL
		LD	(OFFS+2),HL
		LD	(RSEC),HL
DO_HD1:		LD	HL,RSIZE
		CALL	ZERO32
		RET	Z
		CALL	BREAK
		RET	Z
		LD	HL,OFFS+3
		LD	B,4
DO_HD2:		LD	A,(HL)
		CALL	VPUT_BYTE
		DEC	HL
		DJNZ	DO_HD2
		LD	A,(OFFS+1)	;a new sector each 512 bytes
		AND	1
		LD	H,A
		LD	A,(OFFS)
		LD	L,A
		OR	H
		JR	NZ,DO_HD3
		LD	HL,(RSEC)
		CALL	RSECT
		LD	HL,(RSEC)
		INC	HL
		LD	(RSEC),HL
		LD	HL,0
DO_HD3:		LD	DE,SD_RAM_BUFFER
		ADD	HL,DE
		LD	(HDPTR),HL
; This line's bytes: 16, or fewer at the end.
		LD	B,16
		LD	A,(RSIZE+1)
		LD	C,A
		LD	A,(RSIZE+2)
		OR	C
		LD	C,A
		LD	A,(RSIZE+3)
		OR	C
		JR	NZ,DO_HD4
		LD	A,(RSIZE)
		CP	16
		JR	NC,DO_HD4
		LD	B,A
DO_HD4:		LD	A,B
		LD	(HDN),A
		CALL	SAY
		DB	"  ",0
		LD	HL,(HDPTR)
		LD	C,0
DO_HD5:		LD	A,C
		CP	8
		LD	A,' '
		CALL	Z,PUTC
		LD	A,C
		LD	DE,HDN
		EX	DE,HL
		CP	(HL)
		EX	DE,HL
		JR	NC,DO_HD6
		LD	A,(HL)
		CALL	VPUT_BYTE
		INC	HL
		JR	DO_HD7
DO_HD6:		CALL	SAY
		DB	"  ",0
DO_HD7:		LD	A,' '
		CALL	PUTC
		INC	C
		LD	A,C
		CP	16
		JR	NZ,DO_HD5
		LD	A,'|'
		CALL	PUTC
		LD	HL,(HDPTR)
		LD	A,(HDN)
		LD	B,A
DO_HD8:		LD	A,(HL)
		INC	HL
		CP	' '
		JR	C,DO_HD9
		CP	DEL
		JR	C,DO_HD10
DO_HD9:		LD	A,'.'
DO_HD10:		CALL	PUTC
		DJNZ	DO_HD8
		LD	A,'|'
		CALL	PUTC
		CALL	CRLF
		LD	A,(HDN)
		LD	E,A
		LD	D,0
		LD	HL,OFFS
		CALL	ADDDE32
		LD	HL,RSIZE
		CALL	SUBDE32
		JP	DO_HD1

; The 4 bytes at HL, plus or less DE.
ADDDE32:	LD	A,(HL)
		ADD	A,E
		LD	(HL),A
		INC	HL
		LD	A,(HL)
		ADC	A,D
		LD	(HL),A
		INC	HL
		LD	A,(HL)
		ADC	A,0
		LD	(HL),A
		INC	HL
		LD	A,(HL)
		ADC	A,0
		LD	(HL),A
		RET
SUBDE32:	LD	A,(HL)
		SUB	E
		LD	(HL),A
		INC	HL
		LD	A,(HL)
		SBC	A,D
		LD	(HL),A
		INC	HL
		LD	A,(HL)
		SBC	A,0
		LD	(HL),A
		INC	HL
		LD	A,(HL)
		SBC	A,0
		LD	(HL),A
		RET

; Open the file named by word 1: FAIL when it is not there.
OPENARG1:	LD	A,1
		CALL	ARG
		LD	DE,RNAME
		CALL	TONAME
		CALL	ROPEN
		LD	HL,MNOFILE
		JP	Z,FAIL
		RET

; NAME = word A.
ARGNAME:	CALL	ARG
		LD	DE,NAME
		JP	TONAME

; ---------------------------------------------------------------------
; rm FILE

DO_RM:		LD	A,1
		CALL	ARGNAME
		CALL	FIND
		LD	HL,MNOFILE
		JP	NZ,FAIL
		LD	A,(EATTR)
		AND	11H
		LD	HL,MRDONLY
		JP	NZ,FAIL
		LD	HL,(EFIRST)
		CALL	FREECHAIN
		CALL	ENTRY
		LD	(HL),0E5H
		CALL	DIRTY
		JP	SYNC

; ---------------------------------------------------------------------
; mv FILE NEW

DO_MV:		LD	A,2
		CALL	ARGNAME
		CALL	FIND
		LD	HL,MEXISTS
		JP	Z,FAIL
		LD	HL,NAME
		LD	DE,NEWNAME
		LD	BC,11
		LDIR
		LD	A,1
		CALL	ARGNAME
		CALL	FIND
		LD	HL,MNOFILE
		JP	NZ,FAIL
		LD	A,(EATTR)
		AND	01H
		LD	HL,MRDONLY
		JP	NZ,FAIL
		CALL	ENTRY
		EX	DE,HL
		LD	HL,NEWNAME
		LD	BC,11
		LDIR
		CALL	DIRTY
		JP	FLUSH

; ---------------------------------------------------------------------
; cp FILE NEW

DO_CP:		CALL	OPENARG1
		LD	A,2
		CALL	ARGNAME
		LD	HL,RNAME
		LD	DE,NAME
		LD	B,11
DO_CP1:		LD	A,(DE)
		CP	(HL)
		JR	NZ,DO_CP2
		INC	HL
		INC	DE
		DJNZ	DO_CP1
		LD	HL,MSAME
		JP	FAIL
DO_CP2:		CALL	WOPEN
		LD	HL,0
		LD	(RSEC),HL
DO_CP3:		LD	HL,RSIZE
		CALL	ZERO32
		JP	Z,WCLOSE
		LD	HL,(RSEC)
		CALL	RSECT
		LD	HL,(RSEC)
		INC	HL
		LD	(RSEC),HL
		LD	BC,512		;a sector, or what is left
		LD	A,(RSIZE+3)
		LD	D,A
		LD	A,(RSIZE+2)
		OR	D
		JR	NZ,DO_CP4
		LD	HL,(RSIZE)
		OR	A
		SBC	HL,BC
		JR	NC,DO_CP4
		LD	BC,(RSIZE)
DO_CP4:		LD	D,B
		LD	E,C
		LD	HL,RSIZE
		CALL	SUBDE32
		LD	A,B		;a whole sector: straight to WBUF
		CP	2
		JR	NZ,DO_CP45
		LD	HL,(WPOS)
		LD	A,H
		OR	L
		JR	NZ,DO_CP45
		LD	HL,SD_RAM_BUFFER
		LD	DE,WBUF
		LDIR
		CALL	WFULL
		JR	DO_CP3
DO_CP45:	LD	HL,SD_RAM_BUFFER
		LD	DE,CPBUF
		PUSH	BC
		LDIR			;the ROM's buffer is wanted for the writing
		POP	BC
		LD	HL,CPBUF
DO_CP5:		LD	A,(HL)
		CALL	WBYTE
		INC	HL
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,DO_CP5
		JR	DO_CP3

; ---------------------------------------------------------------------
; mk FILE SIZE|FILE

DO_MK:		LD	A,2
		CALL	ARG
		PUSH	HL
		CALL	GETDEC
		POP	HL
		JR	NC,DO_MK1
		LD	DE,RNAME	;the size of a file
		CALL	TONAME
		CALL	ROPEN
		LD	HL,MNOFILE
		JP	Z,FAIL
		LD	HL,RSIZE
		LD	DE,N32
		CALL	MOV32
DO_MK1:		LD	HL,N32
		LD	DE,MKLEFT
		CALL	MOV32
		LD	A,1
		CALL	ARGNAME
		CALL	FIND
		LD	HL,MEXISTS
		JP	Z,FAIL
		CALL	WOPEN
		LD	HL,WBUF		;whole sectors of E5, an empty CP/M
		LD	(HL),0E5H	;directory's byte
		LD	DE,WBUF+1
		LD	BC,511
		LDIR
DO_MK1A:	LD	A,(MKLEFT+1)	;512 or more left
		AND	0FEH
		LD	HL,MKLEFT+2
		OR	(HL)
		INC	HL
		OR	(HL)
		JR	Z,DO_MK2
		CALL	WFULL
		LD	DE,512
		LD	HL,MKLEFT
		CALL	SUBDE32
		LD	A,'.'
		CALL	PUTC
		JR	DO_MK1A
DO_MK2:		LD	HL,MKLEFT	;then a byte at a time
		CALL	ZERO32
		JR	Z,DO_MK3
		LD	A,0E5H
		CALL	WBYTE
		LD	DE,1
		LD	HL,MKLEFT
		CALL	SUBDE32
		LD	A,(WPOS)	;a dot a sector
		LD	HL,WPOS+1
		OR	(HL)
		LD	A,'.'
		CALL	Z,PUTC
		JR	DO_MK2
DO_MK3:		CALL	WCLOSE
		JP	CRLF

; ---------------------------------------------------------------------
; fw FILE
;
; The file goes into RAM bank FWBANK from 0000, a sector at a time: with
; the ROM at 0000, a write there goes to the bank that port CC selects.
; Then a few bytes copied above 8000 select that bank and RAM, and jump
; to 0000 for a cold start.  A firmware built to run from a bank
; (v15jr-bank15) keeps it selected; the reset button brings the ROM back.  Run from the ROM: a
; firmware already in the bank would be written over under itself.

FWBANK		EQU	15

DO_FW:		CALL	OPENARG1
		LD	HL,RSIZE	;1 to 8000H bytes
		CALL	ZERO32
		JP	Z,DO_FW9
		LD	A,(RSIZE+3)
		LD	HL,RSIZE+2
		OR	(HL)
		JR	NZ,DO_FW9
		LD	HL,(RSIZE)
		LD	DE,8001H
		OR	A
		SBC	HL,DE
		JR	NC,DO_FW9
		LD	HL,0
		LD	(RSEC),HL
		LD	(FWAT),HL
DO_FW1:		LD	HL,RSIZE
		CALL	ZERO32
		JR	Z,DO_FW3
		LD	HL,(RSEC)
		CALL	RSECT
		LD	HL,(RSEC)
		INC	HL
		LD	(RSEC),HL
		LD	A,I		;P/V: interrupts were on
		PUSH	AF
		DI
		IN	A,(ACE_OUT)
		LD	(FWMCR),A
		AND	0F0H
		OR	FWBANK
		OUT	(ACE_OUT),A
		LD	HL,SD_RAM_BUFFER
		LD	DE,(FWAT)
		LD	BC,512		;the last sector whole: at most to 7FFF
		LDIR
		LD	(FWAT),DE
		LD	A,(FWMCR)
		OUT	(ACE_OUT),A
		POP	AF
		JP	PO,DO_FW2
		EI
DO_FW2:		LD	A,'.'
		CALL	PUTC
		LD	DE,512
		LD	HL,RSIZE
		CALL	SUBDE32
		JR	NC,DO_FW1
		LD	HL,0		;under a sector was left
		LD	(RSIZE),HL
		LD	(RSIZE+2),HL
		JR	DO_FW1
DO_FW3:		CALL	CRLF
		LD	HL,FWGO
		LD	DE,FWRUN
		LD	BC,FWGOLEN
		LDIR
		JP	FWRUN
DO_FW9:		LD	HL,MFWSIZE
		JP	FAIL

; Copied to FWRUN and run there, since the ROM under it goes.  The RAM
; signature goes first: a warm start would keep the ROM's pointers into
; its own code, which the new firmware has at other addresses.
FWGO:		DI
		XOR	A
		LD	(RAMSIG),A
		IN	A,(ACE_OUT)
		AND	0F0H
		OR	FWBANK
		OUT	(ACE_OUT),A
		LD	A,1
		LD	(RRSTATE),A
		OUT	(RAMROM),A
		JP	0
FWGOLEN		EQU	$-FWGO

; ---------------------------------------------------------------------

MFAT:		DB	"the SD card's FAT was not read",0
MREAD:		DB	"the SD card did not answer",0
MWRITE:		DB	"the SD card did not take a sector",0
MFULL:		DB	"the SD card is full",0
MDIRFULL:	DB	"the SD card's directory is full",0
MRDONLY:	DB	"that file is read only, or a directory",0
MBADNAME:	DB	"not a name for the SD card: 8 characters, a dot, 3",0
MNOFILE:	DB	"no such file",0
MEXISTS:	DB	"there is a file of that name",0
MSAME:		DB	"a file onto itself",0
MFWSIZE:	DB	"not a firmware: 1 to 32768 bytes",0
MWHAT:		DB	"ls hd cp mv rm mk rx sx vi fw q, or ? for each one's words",0
MNOINIT:	DB	"this ROM's card routines were not found",0
MNOCARD:	DB	"sdtools: no SD card",0
MBYE:		DB	"sdtools: done",0

		INCLUDE	con.inc
		INCLUDE	fat.inc
		INCLUDE	xmodem.inc
		INCLUDE	vi.inc

; ---------------------------------------------------------------------
; RAM.  The file block first, on a page of its own.

		IF	INROM
		IF	$ > RAM_FREE
		ERROR	the code runs past the ROM
		ENDIF
		ORG	RAM_FREE
		ELSE
		ORG	($ + 0FFH) & 0FF00H
		ENDIF
RFCB:		DS	32		;the file read, through the ROM
RNAME		EQU	RFCB+SB_NAME
RSIZE:		DS	4		;its bytes not yet read
RSEC:		DS	2		;its next sector
NAME:		DS	11		;the file found or written
NEWNAME:	DS	11
LINE:		DS	LINELEN
ARGC:		DS	1
ARGV:		DS	NARGS*2
USAGE:		DS	2
INITAT:		DS	2
DECW:		DS	1
DECBUF:		DS	11
N32:		DS	4
OFFS:		DS	4
HDPTR:		DS	2
HDN:		DS	1
MKLEFT:		DS	4
T32:		DS	4
U32:		DS	4
SHIFT:		DS	1		;log2 of sectors a cluster
MAXC:		DS	2		;the card's last cluster
HINT:		DS	2		;where to look for a free one
DSEC:		DS	4		;the directory sector in the buffer
DPTR:		DS	2		;the entry in it
DLEFT:		DS	2		;entries not yet seen
ESEC:		DS	4		;the entry found, its sector
EPTR:		DS	2		;and where in it
EATTR:		DS	1
EFIRST:		DS	2		;its first cluster
FSEC:		DS	4		;the first free entry, its sector
FPTR:		DS	2		;and where in it; 0 for none
COUNT:		DS	2
CLUS:		DS	2
FLO:		DS	2		;the FAT's sectors changed, from
FHI:		DS	2		;and to
WRITEAT:	DS	2		;the ROM's SD_WRITE_SEC
FPAT:		DS	2
SCOPY:		DS	1
WACTIVE:	DS	1		;a file is being written
WEXIST:		DS	1		;and replaces one
WFIRST:		DS	2		;its chain
WLAST:		DS	2
WSIZE:		DS	4		;its bytes
WPOS:		DS	2		;in WBUF
WLEFT:		DS	1		;sectors left in its cluster
WSEC:		DS	4		;its next sector
WBUF:		DS	512
CPBUF:		DS	512
XMODE:		DS	1		;'C' for a CRC, NAK for a checksum
XBLK:		DS	1		;the block wanted next
XGOTB:		DS	1		;the block come
XTRY:		DS	1
XLEN:		DS	2		;its bytes
XHELD:		DS	2		;the bytes of the one held
XCUR:		DS	2		;the buffer being filled
XOLD:		DS	2		;the one held
XCRC:		DS	2		;sx: the block's CRC; rx: the one come with it
XOFF:		DS	2		;sx: where in the sector
XBUFA:		DS	1024
XBUFB:		DS	1024
FAILTO:		DS	2		;where FAIL goes instead of the prompt
FAILSP:		DS	2		;and the stack it goes with
FWAT:		DS	2		;fw: where the next sector goes
FWMCR:		DS	1		;port CC as it was
FWRUN:		DS	FWGOLEN
TEND:		DS	2		;vi: the text's end
TOP:		DS	2		;the screen's first line
CUR:		DS	2		;the cursor
VDOS:		DS	1		;the file's lines end CR LF
VMOD:		DS	1		;changed since written
VMSG:		DS	2		;for the status line
VSAID:		DS	1		;the status line holds something
VFULL:		DS	1		;the screen to draw again
VREST:		DS	1		;from the cursor's line down
VONE:		DS	1		;the cursor's line
VNUM:		DS	1		;a count was typed
VCOUNT:		DS	2
VPEND:		DS	1		;a key read after an ESC
VLN:		DS	2
VLNS:		DS	2
VAFTER:		DS	1
VRP:		DS	2
VRN:		DS	2
VPAT:		DS	2
PUTWN:		DS	4
YLINES:		DS	1		;what is kept is lines
YLEN:		DS	2
SPAT:		DS	LINELEN		;the text / looks for
VLINE0:		DS	LINELEN		;a line typed on the status line
YBUF:		DS	YMAX
		DS	256
STACK:
TBUF:				;the text, to the ROM's RAM
TLIM		EQU	RAM_TOP

		IF	TBUF + 8192 > TLIM
		ERROR	vi has less than 8K for a file
		ENDIF

