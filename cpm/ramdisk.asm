; ramdisk -- drive E:, a disk in the SIO board's RAM banks.
;
;	ramdisk			put E: in, or say what it holds
;	ramdisk format		empty it
;
; For the Z80 Membership Card's CP/M 2.2 (ZMC ROM v1.5) with the SIO
; board's 512K: sixteen banks of 32K under the ROM, picked by the low four
; bits of the 8250's modem control register.  CP/M runs in one of them;
; E: is every other bank that answers.
;
; A small driver goes in the memory between the BIOS and the loader and
; takes over the BIOS's disk entries: E: is its own, every other drive
; goes on to the BIOS.  A reset loads the BIOS again and takes the driver
; out; the banks keep what they held, and running ramdisk again finds the
; disk where it was.  Power off empties them.

		INCLUDE	zmc.inc

MCR		EQU	0CCH		;8250 modem control: the bank
BANKREC		EQU	256		;records of 128 bytes in a bank
DRIVEE		EQU	4
PROBEAT		EQU	7FF0H		;a byte each bank is tried at

; The one loader this driver has a place in: Z80MC_GO of 10 Dec 2018,
; BIOS at EE00.  Its listing leaves F143-F3FF unused between the BIOS's
; last byte and the loader's menu.
WBOOTV		EQU	0EE03H
LOADERID	EQU	0F405H		;after CALL PRINTI and CR LF
DRVAT		EQU	0F143H
DRVEND		EQU	0F400H
PROBERUN	EQU	8200H		;the bank probe runs above the banks

		ORG	0100H

START:		LD	SP,HSTACK
		CALL	INIT
		LD	DE,MNOSYS
		JP	Z,FAIL

; This loader, and no other.
		LD	HL,(0001H)
		LD	DE,WBOOTV
		OR	A
		SBC	HL,DE
		LD	DE,MLOADER
		JP	NZ,FAIL
		LD	HL,LOADERID
		LD	DE,IDTEXT
		LD	B,IDLEN
ID1:		LD	A,(DE)
		CP	(HL)
		JR	NZ,BADLDR
		INC	HL
		INC	DE
		DJNZ	ID1
		JR	ARGS
BADLDR:		LD	DE,MLOADER
		JP	FAIL
BADUSE:		LD	DE,MUSAGE
		JP	FAIL

ARGS:		LD	A,(FCB1+1)
		CP	' '
		JR	Z,ARGS1
		LD	HL,FCB1+1
		LD	DE,WFORMAT
		LD	B,8
ARGS0:		LD	A,(DE)
		CP	(HL)
		JR	NZ,BADUSE
		INC	HL
		INC	DE
		DJNZ	ARGS0
		LD	A,1
		LD	(WIPE),A
ARGS1:

; Already in: its SELDSK entry is the driver's.
		LD	HL,(WBOOTV+25)
		LD	DE,D_SELDSK
		OR	A
		SBC	HL,DE
		JR	NZ,FRESH
		LD	A,(WIPE)
		OR	A
		JP	Z,SAY
		JP	WIPEIT

; Copy the driver and the probe to where they run.
FRESH:		LD	HL,DRIVER
		LD	DE,DRVAT
		LD	BC,DRIVERLEN
		LDIR
		LD	HL,PROBE
		LD	DE,PROBERUN
		LD	BC,PROBELEN
		LDIR

		IN	A,(MCR)
		LD	(D_MCR0),A
		AND	0F0H
		LD	(D_MCRHI),A
		CALL	P_PROBE
		LD	A,(D_NB)
		OR	A
		LD	DE,MNOBANKS
		JP	Z,FAIL

; Sixteen blocks of 2K a bank; the last block of the last bank is not the
; disk's, and holds the mark a later run knows it by.
		LD	L,A
		LD	H,0
		ADD	HL,HL
		ADD	HL,HL
		ADD	HL,HL
		ADD	HL,HL
		DEC	HL
		DEC	HL
		LD	(D_DPB+5),HL

; The directory buffer is the one the BIOS gives every drive.
		LD	HL,(DPH0)
		LD	DE,8
		ADD	HL,DE
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		LD	(D_DPH+8),DE

; The mark: is the disk the same set of banks a run left?
		CALL	MARKAT
		LD	HL,D_BUF2
		LD	(D_DMA),HL
		CALL	D_RDREC
		LD	HL,D_BUF2
		LD	DE,D_MARK
		LD	B,MARKLEN
MARK1:		LD	A,(DE)
		CP	(HL)
		JR	NZ,MARK2
		INC	HL
		INC	DE
		DJNZ	MARK1
		JR	MARK3
MARK2:		LD	A,1
		LD	(WIPE),A
MARK3:		LD	A,(WIPE)
		OR	A
		CALL	NZ,FORMAT

; Take over the BIOS's entries, keeping where each went.
		LD	HL,HOOKS
		LD	B,NHOOKS
HOOK1:		PUSH	BC
		LD	E,(HL)		;the entry's operand
		INC	HL
		LD	D,(HL)
		INC	HL
		PUSH	HL
		EX	DE,HL
		LD	E,(HL)		;DE = the BIOS's routine
		INC	HL
		LD	D,(HL)
		DEC	HL
		EX	(SP),HL		;the table again; the operand kept
		LD	C,(HL)		;where the driver keeps the routine
		INC	HL
		LD	B,(HL)
		INC	HL
		LD	A,E
		LD	(BC),A
		INC	BC
		LD	A,D
		LD	(BC),A
		LD	E,(HL)		;the driver's routine
		INC	HL
		LD	D,(HL)
		INC	HL
		EX	(SP),HL		;the operand; the table kept
		LD	(HL),E
		INC	HL
		LD	(HL),D
		POP	HL
		POP	BC
		DJNZ	HOOK1

SAY:		CALL	SAYSIZE
		LD	A,(WIPE)
		OR	A
		LD	DE,MKEPT
		JR	Z,SAY1
		LD	DE,MNEWDISK
SAY1:		CALL	PUTS
		JP	0		;BDOS logs E: in afresh

; ramdisk format, with E: in.
WIPEIT:		CALL	FORMAT
		JR	SAY

; "E: 478K in 15 banks"
SAYSIZE:	LD	DE,ME
		CALL	PUTS
		LD	HL,(D_DPB+5)
		INC	HL
		ADD	HL,HL
		CALL	PUTDEC
		LD	DE,MKIN
		CALL	PUTS
		LD	A,(D_NB)
		LD	L,A
		LD	H,0
		CALL	PUTDEC
		LD	DE,MBANKS
		JP	PUTS

; An empty directory, then the mark.
FORMAT:		LD	HL,D_BUF2
		LD	(HL),0E5H
		LD	DE,D_BUF2+1
		LD	BC,127
		LDIR
		LD	HL,D_BUF2
		LD	(D_DMA),HL
		LD	HL,0
		LD	(D_TRK),HL
		LD	B,16		;64 entries of 32 bytes
FORMAT1:	PUSH	BC
		LD	A,16
		SUB	B
		LD	L,A
		LD	H,0
		LD	(D_SEC),HL
		CALL	D_WRREC
		POP	BC
		DJNZ	FORMAT1
		CALL	MARKAT
		LD	HL,D_MARK
		LD	DE,D_BUF2
		LD	BC,128
		LDIR
		LD	HL,D_BUF2
		LD	(D_DMA),HL
		JP	D_WRREC

; The mark's record: the last of the last bank.
MARKAT:		LD	A,(D_NB)
		DEC	A
		LD	L,A
		LD	H,0
		LD	(D_TRK),HL
		LD	HL,BANKREC-1
		LD	(D_SEC),HL
		RET

; Each BIOS entry taken over: the entry's operand, where the driver keeps
; the BIOS's routine, the driver's routine.
HOOKS:		DW	WBOOTV+22,D_OHOME+1,D_HOME
		DW	WBOOTV+25,D_OSEL+1,D_SELDSK
		DW	WBOOTV+28,D_OTRK+1,D_SETTRK
		DW	WBOOTV+31,D_OSEC+1,D_SETSEC
		DW	WBOOTV+34,D_ODMA+1,D_SETDMA
		DW	WBOOTV+37,D_OREAD+1,D_READ
		DW	WBOOTV+40,D_OWRITE+1,D_WRITE
NHOOKS		EQU	($-HOOKS)/6

FAIL:		PUSH	DE
		LD	DE,MRAM
		CALL	PUTS
		POP	DE
		CALL	PUTS
		JP	0

MRAM:		DB	"ramdisk: $"
MUSAGE:		DB	"ramdisk [format]",13,10,"$"
MLOADER:	DB	"this is not the loader of 10 Dec 2018, the one ramdisk knows a place in",13,10,"$"
MNOBANKS:	DB	"no RAM bank answers but CP/M's",13,10,"$"
ME:		DB	"E: $"
MKIN:		DB	"K in $"
MBANKS:		DB	" banks$"
MKEPT:		DB	", kept",13,10,"$"
MNEWDISK:	DB	", empty",13,10,"$"
WFORMAT:	DB	"FORMAT  "
IDTEXT:		DB	"Z80MC CP/M LOADER.  Dec 10, 2018"
IDLEN		EQU	$-IDTEXT
WIPE:		DB	0

		INCLUDE	zmclib.inc

; =====================================================================
; The driver, run at DRVAT.  Everything it touches is at DRVAT and up:
; while another bank is in, 0000-7FFF is that bank.

DRIVER:
		RORG	DRVAT

D_SELDSK:	LD	A,C
		CP	DRIVEE
		JR	Z,D_SEL1
		XOR	A
		LD	(D_ON),A
D_OSEL:		JP	0
D_SEL1:		LD	A,1
		LD	(D_ON),A
		LD	HL,D_DPH
		RET

D_HOME:		LD	HL,0
		LD	(D_TRK),HL
D_OHOME:	JP	0
D_SETTRK:	LD	(D_TRK),BC
D_OTRK:		JP	0
D_SETSEC:	LD	(D_SEC),BC
D_OSEC:		JP	0
D_SETDMA:	LD	(D_DMA),BC
D_ODMA:		JP	0

D_READ:		LD	A,(D_ON)
		OR	A
		JR	NZ,D_RDREC
D_OREAD:	JP	0
D_WRITE:	LD	A,(D_ON)
		OR	A
		JR	NZ,D_WRREC
D_OWRITE:	JP	0

; Read the record at D_TRK, D_SEC to D_DMA.  A = 0, or 1 past the disk.
D_RDREC:	CALL	D_WHERE
		RET	NZ
		LD	A,I		;P/V: interrupts were on
		PUSH	AF
		DI
		CALL	D_BANK
		LD	DE,D_BUF
		LD	BC,128
		LDIR
		CALL	D_HOMEBANK
		POP	AF
		JP	PO,D_RD1
		EI
D_RD1:		LD	HL,D_BUF
		LD	DE,(D_DMA)
		LD	BC,128
		LDIR
		XOR	A
		RET

; Write the record at D_DMA to D_TRK, D_SEC.
D_WRREC:	CALL	D_WHERE
		RET	NZ
		PUSH	HL
		LD	HL,(D_DMA)
		LD	DE,D_BUF
		LD	BC,128
		LDIR
		POP	DE
		LD	A,I
		PUSH	AF
		DI
		CALL	D_BANK
		LD	HL,D_BUF
		LD	BC,128
		LDIR
		CALL	D_HOMEBANK
		POP	AF
		JP	PO,D_WR1
		EI
D_WR1:		XOR	A
		RET

; HL = the record's address in its bank, D_NIB = the bank.  A = 1 and NZ
; past the disk.
D_WHERE:	LD	HL,(D_TRK)
		LD	A,H
		OR	A
		JR	NZ,D_WH1
		LD	A,(D_NB)
		DEC	A
		CP	L
		JR	C,D_WH1
		LD	DE,D_BANKS
		ADD	HL,DE
		LD	A,(HL)
		LD	(D_NIB),A
		LD	HL,(D_SEC)
		LD	A,H
		OR	A
		JR	NZ,D_WH1
		LD	H,L		;* 128
		LD	L,A
		SRL	H
		RR	L
		XOR	A
		RET
D_WH1:		LD	A,1
		OR	A
		RET

D_BANK:		LD	A,(D_MCRHI)
		LD	B,A
		LD	A,(D_NIB)
		OR	B
		OUT	(MCR),A
		RET
D_HOMEBANK:	LD	A,(D_MCR0)
		OUT	(MCR),A
		RET

D_DPH:		DW	0,0,0,0,0,D_DPB,D_CSV,D_ALV
D_DPB:		DW	BANKREC		;records a track: a track is a bank
		DB	4		;2K blocks
		DB	15
		DB	1		;extent mask, fewer than 256 blocks
		DW	0		;blocks - 1, set at install
		DW	63		;directory entries - 1
		DB	80H		;the directory's one block
		DB	0
		DW	0		;never changed by hand: no check vector
		DW	0		;no system tracks
D_MARK:		DB	"ZMC RAM DISK 1"
D_NB:		DB	0		;banks
D_BANKS:	DS	15		;their four bits, in order
MARKLEN		EQU	$-D_MARK
		DS	128-MARKLEN	;the rest of the mark's record
D_ON:		DB	0		;E: is selected
D_TRK:		DW	0
D_SEC:		DW	0
D_DMA:		DW	0
D_NIB:		DB	0
D_MCR0:		DB	0		;modem control as CP/M runs
D_MCRHI:	DB	0		;its top four bits
D_CSV:		DB	0
D_ALV:		DS	30		;a bit a block
D_BUF:		DS	128
D_BUF2:		DS	128
D_TOP:
		REND
DRIVERLEN	EQU	$-DRIVER

		IF	D_TOP > DRVEND
		ERROR	the driver does not fit between the BIOS and the loader
		ENDIF

; =====================================================================
; The probe, run at PROBERUN: which banks answer, each by itself.  Each
; bank's byte at PROBEAT is kept and put back; a bank that reads back what
; another was given is the same RAM, and a bank that is CP/M's is never
; the disk's.

PROBE:
		RORG	PROBERUN

P_PROBE:	LD	A,I
		PUSH	AF
		DI
		LD	B,0
P_1:		CALL	P_SEL		;keep every bank's byte
		LD	A,(PROBEAT)
		LD	HL,P_KEEP
		CALL	P_AT
		LD	(HL),A
		INC	B
		BIT	4,B
		JR	Z,P_1

		LD	C,0A5H		;two patterns
P_2:		LD	B,0
P_3:		CALL	P_SEL		;each bank its own number
		LD	A,B
		XOR	C
		LD	(PROBEAT),A
		INC	B
		BIT	4,B
		JR	Z,P_3
		LD	A,(D_MCR0)	;CP/M's bank last: a bank that is CP/M's
		AND	0FH		;then reads CP/M's number
		LD	B,A
		CALL	P_SEL
		XOR	C
		LD	(PROBEAT),A
		LD	B,0
P_4:		CALL	P_SEL
		LD	A,(PROBEAT)
		XOR	C
		CP	B
		LD	HL,P_BAD
		CALL	P_AT
		JR	Z,P_5
		LD	(HL),1
P_5:		INC	B
		BIT	4,B
		JR	Z,P_4
		LD	A,C
		CPL
		LD	C,A
		CP	05AH
		JR	Z,P_2

		LD	B,0		;put every byte back
P_6:		CALL	P_SEL
		LD	HL,P_KEEP
		CALL	P_AT
		LD	A,(HL)
		LD	(PROBEAT),A
		INC	B
		BIT	4,B
		JR	Z,P_6
		CALL	D_HOMEBANK
		POP	AF
		JP	PO,P_7
		EI

P_7:		LD	A,(D_MCR0)	;the banks that answered, CP/M's left out
		AND	0FH
		LD	E,A
		LD	B,0
		LD	HL,D_BANKS
		XOR	A
		LD	(D_NB),A
P_8:		LD	A,B
		CP	E
		JR	Z,P_9
		PUSH	HL
		LD	HL,P_BAD
		CALL	P_AT
		LD	A,(HL)
		POP	HL
		OR	A
		JR	NZ,P_9
		LD	(HL),B
		INC	HL
		LD	A,(D_NB)
		INC	A
		LD	(D_NB),A
P_9:		INC	B
		BIT	4,B
		JR	Z,P_8
		RET

; Bank B in.  A = B.
P_SEL:		LD	A,(D_MCRHI)
		OR	B
		OUT	(MCR),A
		LD	A,B
		RET

; HL = HL + B.
P_AT:		PUSH	AF
		LD	A,L
		ADD	A,B
		LD	L,A
		LD	A,H
		ADC	A,0
		LD	H,A
		POP	AF
		RET

P_KEEP:		DS	16
P_BAD:		DB	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
		REND
PROBELEN	EQU	$-PROBE

		END	START
