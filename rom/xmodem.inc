; xmodem.inc -- a file onto the card from the serial line, and back.
;
;	rx FILE		receive FILE by XMODEM: blocks of 128 or of 1024,
;			with a CRC, or with a checksum for a sender that
;			has none
;	sx FILE		send FILE by XMODEM, blocks of 128
;
; XMODEM pads the last block with ^Z; rx takes the ^Zs off the end of
; the last block.  A block is written to the card only once the next has
; come, so that the last is known.

SOH		EQU	01H
STX		EQU	02H
EOT		EQU	04H
ACK		EQU	06H
NAK		EQU	15H
CAN		EQU	18H
CTRLZ		EQU	1AH

; The ROM's TIMED_GETCHAR waits A times 15 runs of 256 polls: by the
; poll's cycles in its comments, between a tenth and three tenths of a
; second each, by which serial routines are in use.
XTO_CHAR	EQU	10		;within a block
XTO_START	EQU	30		;for the other end to start
XTRIES		EQU	10

; ---------------------------------------------------------------------
; rx FILE

DO_RX:		LD	A,1
		CALL	ARGNAME
		CALL	WOPEN
		CALL	SAY
		DB	"rx: send the file by XMODEM now",CR,LF,0
		XOR	A
		LD	(XHELD),A
		LD	(XHELD+1),A
		LD	A,1
		LD	(XBLK),A
		LD	HL,XBUFA
		LD	(XCUR),HL
		LD	HL,XBUFB
		LD	(XOLD),HL
		LD	A,'C'
		LD	(XMODE),A
		LD	A,XTRIES
		LD	(XTRY),A
		LD	B,XTRIES*2
RX1:		LD	A,B
		CP	XTRIES		;half the tries for a CRC, then a checksum
		JR	NZ,RX2
		LD	A,NAK
		LD	(XMODE),A
RX2:		LD	A,(XMODE)
		CALL	PUTC
		LD	A,XTO_START
		CALL	VTIMED_GETCHAR
		JR	NC,RX4
		DJNZ	RX1
		LD	HL,MNOSEND
		JP	FAIL

; A block's first byte is in A.
RX3:		LD	A,XTO_START
		CALL	VTIMED_GETCHAR
		JR	NC,RX4
		LD	HL,XTRY
		DEC	(HL)
		LD	HL,MLOST
		JP	Z,XFAIL
		LD	A,NAK
		CALL	PUTC
		JR	RX3
RX4:		CP	SOH
		LD	HL,128
		JR	Z,RX5
		CP	STX
		LD	HL,1024
		JR	Z,RX5
		CP	EOT
		JP	Z,RXEND
		CP	CAN
		JR	Z,RXCAN
		CP	CTRLC
		LD	HL,MSTOPPED
		JP	Z,FAIL
		JR	RX3		;noise
RXCAN:		LD	A,XTO_CHAR
		CALL	VTIMED_GETCHAR
		JR	C,RX3
		CP	CAN
		JR	NZ,RX3
		LD	HL,MCANCEL
		JP	FAIL

RX5:		LD	(XLEN),HL
		CALL	XGET
		LD	(XGOTB),A
		CALL	XGET
		LD	C,A
		LD	A,(XGOTB)
		ADD	A,C
		INC	A
		JR	NZ,RXBAD	;the block's number and its complement
		LD	HL,(XLEN)
		LD	B,H
		LD	C,L
		LD	HL,(XCUR)
RX6:		CALL	XGET
		LD	(HL),A
		INC	HL
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,RX6
; The sum's bytes are read before the sum is worked out: the UART holds
; one byte, and the CRC takes longer than two bytes take to come.
		LD	A,(XMODE)
		CP	'C'
		JR	NZ,RX6A
		CALL	XGET
		LD	(XCRC+1),A
RX6A:		CALL	XGET
		LD	(XCRC),A
		CALL	XSUM		;HL = the sum the block should have
		LD	A,(XMODE)
		CP	'C'
		JR	NZ,RX7
		LD	A,(XCRC+1)
		CP	H
		JR	NZ,RXBAD
RX7:		LD	A,(XCRC)
		CP	L
		JR	NZ,RXBAD
		LD	A,(XGOTB)
		LD	HL,XBLK
		CP	(HL)
		JR	Z,RX8
		INC	A
		CP	(HL)
		JR	Z,RXACK		;the last again: its ACK was lost
		LD	A,CAN
		CALL	PUTC
		CALL	PUTC
		LD	HL,MSTEP
		JP	FAIL

; The block is the next: the one before it goes on to the card.
RX8:		INC	(HL)
		CALL	XWRITE
		LD	HL,(XLEN)
		LD	(XHELD),HL
		LD	HL,(XCUR)
		LD	DE,(XOLD)
		LD	(XOLD),HL
		LD	(XCUR),DE
RXACK:		LD	A,XTRIES
		LD	(XTRY),A
		LD	A,ACK
		CALL	PUTC
		JP	RX3

RXBAD:		CALL	XPURGE
		LD	A,NAK
		CALL	PUTC
		JP	RX3

; The end: the block held, less its ^Zs.
RXEND:		LD	A,ACK
		CALL	PUTC
		LD	HL,(XHELD)
		LD	A,H
		OR	L
		JR	Z,RXEND2
		LD	DE,(XOLD)
		ADD	HL,DE
RXEND1:		DEC	HL
		LD	A,(HL)
		CP	CTRLZ
		JR	NZ,RXEND3
		OR	A
		SBC	HL,DE
		ADD	HL,DE
		JR	NZ,RXEND1
		DEC	HL
RXEND3:		INC	HL
		OR	A
		SBC	HL,DE
		LD	(XHELD),HL
		CALL	XWRITE
RXEND2:		CALL	WCLOSE
		LD	HL,WSIZE
		LD	A,1
		CALL	PUTDEC
		CALL	SAY
		DB	" bytes",CR,LF,0
		RET

; The block held, XHELD bytes at XOLD, on to the file.
XWRITE:		LD	HL,(XHELD)
		LD	B,H
		LD	C,L
		LD	HL,(XOLD)
XWRITE1:	LD	A,B
		OR	C
		RET	Z
		LD	A,(HL)
		CALL	WBYTE
		INC	HL
		DEC	BC
		JR	XWRITE1

; A byte within a block; a time out is the block lost.
XGET:		LD	A,XTO_CHAR
		CALL	VTIMED_GETCHAR
		RET	NC
		POP	HL		;not back to the block
		JR	RXBAD

; Wait for the line to go quiet.
XPURGE:		LD	A,XTO_CHAR
		CALL	VTIMED_GETCHAR
		JR	NC,XPURGE
		RET

; HL = the block's CRC, or (in L) its checksum.
XSUM:		LD	HL,(XLEN)
		LD	B,H
		LD	C,L
		LD	DE,(XCUR)
		LD	HL,0
		LD	A,(XMODE)
		CP	'C'
		JR	NZ,XSUM3
XSUM1:		LD	A,(DE)
		INC	DE
		PUSH	BC
		CALL	CRCB
		POP	BC
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,XSUM1
		RET
XSUM3:		LD	A,(DE)
		INC	DE
		ADD	A,L
		LD	L,A
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,XSUM3
		RET

; HL = the CRC (XMODEM's: x^16 + x^12 + x^5 + 1) of HL then A.
CRCB:		XOR	H
		LD	H,A
		LD	B,8
CRCB1:		ADD	HL,HL
		JR	NC,CRCB2
		LD	A,H
		XOR	10H
		LD	H,A
		LD	A,L
		XOR	21H
		LD	L,A
CRCB2:		DJNZ	CRCB1
		RET

XFAIL:		LD	A,CAN
		CALL	PUTC
		CALL	PUTC
		JP	FAIL

; ---------------------------------------------------------------------
; sx FILE

DO_SX:		CALL	OPENARG1
		CALL	SAY
		DB	"sx: receive the file by XMODEM now",CR,LF,0
		LD	B,XTRIES*6
SX1:		LD	A,XTO_START
		CALL	VTIMED_GETCHAR
		JR	NC,SX2
		DJNZ	SX1
		LD	HL,MNORECV
		JP	FAIL
SX2:		CP	'C'
		JR	Z,SX3
		CP	NAK
		JR	Z,SX3
		CP	CTRLC
		LD	HL,MSTOPPED
		JP	Z,FAIL
		CP	CAN
		LD	HL,MCANCEL
		JP	Z,FAIL
		JR	SX1
SX3:		LD	(XMODE),A
		LD	A,1
		LD	(XBLK),A
		LD	HL,0
		LD	(RSEC),HL
		LD	(XOFF),HL
		LD	HL,128
		LD	(XLEN),HL

SX4:		LD	HL,RSIZE
		CALL	ZERO32
		JP	Z,SXEND
; The next 128 bytes, ^Z after the file's end.
		LD	HL,(XOFF)
		LD	A,H
		OR	L
		JR	NZ,SX5
		LD	HL,(RSEC)
		CALL	RSECT
		LD	HL,(RSEC)
		INC	HL
		LD	(RSEC),HL
		LD	HL,0
SX5:		LD	DE,SD_RAM_BUFFER
		ADD	HL,DE
		LD	DE,XBUFA
		LD	B,128
SX6:		PUSH	HL
		LD	HL,RSIZE
		CALL	ZERO32
		POP	HL
		LD	A,CTRLZ
		JR	Z,SX7
		LD	A,(HL)
		PUSH	AF
		PUSH	HL
		PUSH	DE
		LD	DE,1
		LD	HL,RSIZE
		CALL	SUBDE32
		POP	DE
		POP	HL
		POP	AF
SX7:		LD	(DE),A
		INC	HL
		INC	DE
		DJNZ	SX6
		LD	HL,(XOFF)
		LD	DE,128
		ADD	HL,DE
		LD	A,H
		AND	1
		LD	H,A
		LD	(XOFF),HL
		LD	HL,XBUFA
		LD	(XCUR),HL
		CALL	XSUM
		LD	(XCRC),HL
		LD	A,XTRIES
		LD	(XTRY),A
SX8:		LD	A,SOH
		CALL	PUTC
		LD	A,(XBLK)
		CALL	PUTC
		CPL
		CALL	PUTC
		LD	HL,XBUFA
		LD	B,128
SX9:		LD	A,(HL)
		CALL	PUTC
		INC	HL
		DJNZ	SX9
		LD	HL,(XCRC)
		LD	A,(XMODE)
		CP	'C'
		LD	A,H
		CALL	Z,PUTC
		LD	A,L
		CALL	PUTC
		CALL	SXWAIT
		JR	Z,SX10
		LD	HL,XTRY
		DEC	(HL)
		JR	NZ,SX8
		LD	HL,MLOST
		JP	XFAIL
SX10:		LD	HL,XBLK
		INC	(HL)
		JP	SX4

SXEND:		LD	A,XTRIES
		LD	(XTRY),A
SXEND1:		LD	A,EOT
		CALL	PUTC
		CALL	SXWAIT
		JR	Z,SXEND2
		LD	HL,XTRY
		DEC	(HL)
		JR	NZ,SXEND1
		LD	HL,MLOST
		JP	FAIL
SXEND2:		CALL	SAY
		DB	CR,LF,"sx: sent",CR,LF,0
		RET

; The answer to what was sent: Z for an ACK; a CAN ends it.
SXWAIT:		LD	A,XTO_START
		CALL	VTIMED_GETCHAR
		JR	C,SXWAIT1
		CP	ACK
		RET	Z
		CP	CAN
		JR	NZ,SXWAIT1
		LD	HL,MCANCEL
		JP	FAIL
SXWAIT1:	OR	1
		RET

MNOSEND:	DB	"nothing was sent",0
MNORECV:	DB	"nothing asked for the file",0
MLOST:		DB	"the line lost too many blocks",0
MSTEP:		DB	"the blocks came out of order",0
MCANCEL:	DB	"the other end cancelled",0
MSTOPPED:	DB	"stopped",0
