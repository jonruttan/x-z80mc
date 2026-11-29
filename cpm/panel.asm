; panel -- the front panel's display follows CP/M's disks, and five keys
; pick what it shows.
;
;	panel			put the driver in
;
;	key 1	A01E 0C		drive, track, sector of the last disk call
;	key 2	rd 1234		sectors read
;	key 3	wr 1234		sectors written (the display's w is a u)
;	key 8	0123 45		hours, minutes, seconds since the driver went in
;	key C	c001A2B		the SD card sector in the ROM's buffer
;
; Lamp x2 lights on a read, x3 on a write, x4 while a changed sector
; waits to be written to the card.  Every other key is the ROM's, as
; before; a view of the ROM's (0, E, 5, 6, 9) stays until one of these
; five keys is pressed.
;
; For the Z80 Membership Card's CP/M 2.2 (ZMC ROM v1.5) with the front
; panel.  The ROM's interrupt goes on scanning the display and the keys
; while CP/M runs; it calls a routine for each key and one to draw the
; display, both through vectors in RAM.  The driver is those two
; routines, a step ahead of the interrupt that puts the key routine back
; after the ROM has taken it, and a note taken at each of the BIOS's disk
; entries.
;
; A reset takes the driver out: the ROM sets its vectors again and the
; loader loads the BIOS again.  Only vectors the ROM sets on every reset
; are used; UiVec, which it sets at power on only, is left alone.

		INCLUDE	zmc.inc


		ORG	0100H

START:		LD	HL,(0001H)
		LD	DE,WBOOTV
		OR	A
		SBC	HL,DE
		LD	DE,MLOADER
		JR	NZ,FAIL
		CALL	P_SETUP
		CP	2
		JR	NZ,SAY
FAIL:		PUSH	DE
		LD	DE,MPANEL
		LD	C,9
		CALL	BDOS
		POP	DE
SAY:		LD	C,9
		CALL	BDOS
		JP	0

		INCLUDE	panel.inc

		END	START
