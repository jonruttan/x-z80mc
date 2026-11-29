; zmclib.inc -- routines the card's CP/M programs share.  Included after
; a program's own code.

; Copy the shim up, note the default drive, find A:'s header and file
; block.  Z when A: is not an SD card image.
INIT:		LD	HL,SHIM
		LD	DE,HSHIM
		LD	BC,SHIMLEN
		LDIR
		LD	C,25
		CALL	BDOS
		LD	(CURDRV),A
		LD	C,0
		CALL	SELDSK
		LD	(DPH0),HL
		LD	A,H
		OR	L
		RET	Z
		LD	HL,(FCB_PTR)
		LD	(SDB0),HL
		OR	0FFH
		RET

; The BIOS's SELDSK, three entries past the warm boot's.
SELDSK:		LD	HL,(0001H)
		LD	DE,24
		ADD	HL,DE
		JP	(HL)

; Call the ROM routine at IY.  Runs from its copy at HSHIM.
SHIM:		PUSH	AF
		XOR	A
		LD	(RRSTATE),A
		OUT	(RAMROM),A
		POP	AF
		CALL	HSHIM+(SHIMJP-SHIM)
		PUSH	AF
		LD	A,1
		LD	(RRSTATE),A
		OUT	(RAMROM),A
		POP	AF
		RET
SHIMJP:		JP	(IY)
SHIMLEN		EQU	$-SHIM

; HL = drive A's file block.
BLOCK:		RRCA			;* 32
		RRCA
		RRCA
		LD	E,A
		LD	D,0
		LD	HL,(SDB0)
		ADD	HL,DE
		RET

; Open the file block at HL.  Z when the card has no such file.
OPEN:		LD	(FCB_PTR),HL
		XOR	A
		LD	(VIEW_FLAGS),A
		LD	IY,VSD_OPEN
		JP	HSHIM

; Z when the 11-character name at HL has a wildcard.
WILD:		LD	B,11
WILD1:		LD	A,(HL)
		CP	'?'
		RET	Z
		INC	HL
		DJNZ	WILD1
		OR	0FFH
		RET

; The type at HL becomes BIN when it is blank.
DEFBIN:		LD	A,(HL)
		CP	' '
		RET	NZ
		EX	DE,HL
		LD	HL,BIN
		LD	BC,3
		LDIR
		RET

; HDPB = the disk parameters CPMDISKS.TXT gives for a file of the size
; at HL (4 bytes), as the loader finds them at boot.  CY and DE = what
; went wrong when there are none.  The ROM's line buffer lies over the
; BIOS's allocation vectors: warm boot afterwards.
FINDDPB:	LD	(SIZEP),HL
		XOR	A
		LD	(HCFG),A
		LD	HL,CFGNAME
		LD	DE,HCFG+SB_NAME
		LD	BC,11
		LDIR
		LD	HL,HCFG
		CALL	OPEN
		LD	DE,MNOCFG
		SCF
		RET	Z
FINDDPB1:	LD	IY,VLINE_INPUT
		CALL	HSHIM
		LD	DE,MNOSIZE
		SCF
		RET	NZ
		LD	DE,HX32
		LD	B,4
FINDDPB2:	PUSH	BC
		LD	IY,VASC2BIN
		CALL	HSHIM
		POP	BC
		JR	C,FINDDPB1	;not a size line
		INC	DE
		DJNZ	FINDDPB2
		PUSH	HL
		LD	HL,(SIZEP)
		LD	DE,HX32
		LD	B,4
FINDDPB3:	LD	A,(DE)
		CP	(HL)
		JR	NZ,FINDDPB4
		INC	HL
		INC	DE
		DJNZ	FINDDPB3
FINDDPB4:	POP	HL
		JR	NZ,FINDDPB1
		INC	HL		;the space after the size
		LD	DE,HDPB
		LD	B,15
FINDDPB5:	PUSH	BC
		LD	IY,VASC2BIN
		CALL	HSHIM
		POP	BC
		JR	C,FINDDPB6
		INC	DE
		DJNZ	FINDDPB5
		OR	A
		RET
FINDDPB6:	LD	DE,MBADCFG
		RET

; ---------------------------------------------------------------------
; The console.

PUTC:		PUSH	HL
		PUSH	DE
		PUSH	BC
		LD	E,A
		LD	HL,COL
		INC	(HL)
		LD	C,2
		CALL	BDOS
		POP	BC
		POP	DE
		POP	HL
		RET

CRLF:		LD	A,13
		CALL	PUTC
		LD	A,10
		CALL	PUTC
		XOR	A
		LD	(COL),A
		RET

; Blanks up to column A.
TAB:		PUSH	HL
		LD	HL,COL
TAB1:		CP	(HL)
		JR	C,TAB2
		JR	Z,TAB2
		PUSH	AF
		LD	A,' '
		CALL	PUTC
		POP	AF
		JR	TAB1
TAB2:		POP	HL
		RET

; The line at DE, which ends "$".
PUTS:		LD	C,9
		JP	BDOS

; B characters at HL, the blanks left out.
PUTN:		LD	A,(HL)
		INC	HL
		CP	' '
		CALL	NZ,PUTC
		DJNZ	PUTN
		RET

; The 11-character name at HL as NAME.TYP.
PUTNAME:	LD	B,8
		CALL	PUTN
		LD	A,'.'
		CALL	PUTC
		LD	B,3
		JR	PUTN

; A 4-byte size as kilobytes; HL is at its second byte.
PUTK:		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		INC	HL
		LD	A,(HL)
		SRL	A		;bytes / 1024
		RR	D
		RR	E
		SRL	A
		RR	D
		RR	E
		EX	DE,HL
		CALL	PUTDEC
		LD	A,'K'
		JP	PUTC

; HL in decimal.
PUTDEC:		LD	B,0		;no digit yet
		LD	DE,-10000
		CALL	DIGIT
		LD	DE,-1000
		CALL	DIGIT
		LD	DE,-100
		CALL	DIGIT
		LD	DE,-10
		CALL	DIGIT
		LD	A,L
		ADD	A,'0'
		JP	PUTC
DIGIT:		LD	A,'0'-1
DIGIT1:		INC	A
		ADD	HL,DE
		JR	C,DIGIT1
		SBC	HL,DE
		CP	'0'
		JR	NZ,DIGIT2
		INC	B
		DEC	B
		RET	Z
DIGIT2:		LD	B,1
		JP	PUTC

MNOCFG:		DB	"no CPMDISKS.TXT on the SD card",13,10,"$"
MNOSIZE:	DB	"CPMDISKS.TXT lists no disk of that size",13,10,"$"
MBADCFG:	DB	"bad parameters in CPMDISKS.TXT",13,10,"$"
MNOSYS:		DB	"drive A: is not an SD card image",13,10,"$"
MBADNAME:	DB	"one image, no wildcards",13,10,"$"
MNOFILE:	DB	"no such image on the SD card",13,10,"$"

BIN:		DB	"BIN"
CFGNAME:	DB	"CPMDISKSTXT"
COL:		DB	0

CURDRV:		DS	1
DPH0:		DS	2		;A:'s header
SDB0:		DS	2		;A:'s file block
SIZEP:		DS	2
