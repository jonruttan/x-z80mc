; panelgo -- the loader Z80MC_GO of 10 Dec 2018 with the panel driver
; put in at every boot, before CP/M starts.
;
; This is not a whole loader: its HEX goes after the loader's own
; records and before their end record, so that the ROM loads the loader,
; then this over it, and starts at the loader's first record as before.
;
;	the loader's HEX but its last line, panelgo.hex, the last line
;
; The two jumps by which the boot menu starts CP/M (the C key, and the
; auto boot's timeout) are sent here instead; the driver is put in as
; panel does it, then CP/M starts.  If it cannot be put in, the reason is
; printed and CP/M starts without it.  See panel.asm for the keys and
; lamps; panel answers "panel is in" after such a boot.

		INCLUDE	zmc.inc

; The 10 Dec 2018 loader, from its listing.
CBOOTV		EQU	0EE00H		;the BIOS's cold start
PUT_CHAR	EQU	0F0F9H		;the BIOS's console out, A = the character
TO_DOTS		EQU	0F577H		;JP C,CBOOTV: the auto boot timed out
TO_KEY		EQU	0F586H		;JP Z,CBOOTV: the C key

; Low memory: free until CP/M is loaded, above where FINDAT is copied.
		ORG	9000H

PG_BOOT:	LD	DE,PG_NL	;after the menu's echo of C
		CALL	PG_SAY
		CALL	P_SETUP
		CP	2
		JR	NZ,PG_1
		PUSH	DE
		LD	DE,MPANEL
		CALL	PG_SAY
		POP	DE
PG_1:		CALL	PG_SAY
		JP	CBOOTV

; Print the text at DE, up to its "$".
PG_SAY:		LD	A,(DE)
		CP	'$'
		RET	Z
		PUSH	DE
		CALL	PUT_CHAR
		POP	DE
		INC	DE
		JR	PG_SAY

PG_NL:		DB	13,10,"$"

		INCLUDE	panel.inc

		IF	FINDAT + FINDERLEN > PG_BOOT
		ERROR	the ROM search is copied over panelgo
		ENDIF

; The two jumps' operands.
		ORG	TO_DOTS+1
		DW	PG_BOOT
		ORG	TO_KEY+1
		DW	PG_BOOT

		END
