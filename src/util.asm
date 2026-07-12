; C-BIOS utility routines
;
; Copyright (c) 2004 Maarten ter Huurne.  All rights reserved.
;
; Redistribution and use in source and binary forms, with or without
; modification, are permitted provided that the following conditions
; are met:
; 1. Redistributions of source code must retain the above copyright
;    notice, this list of conditions and the following disclaimer.
; 2. Redistributions in binary form must reproduce the above copyright
;    notice, this list of conditions and the following disclaimer in the
;    documentation and/or other materials provided with the distribution.
;
; THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
; IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES
; OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.
; IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY DIRECT, INDIRECT,
; INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT
; NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
; DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
; THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
; (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF
; THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
;

;----------------------------------
; Generic routine that implements a jump table.
; Input:   HL = address of jump table
;          A  = index in table
; Changes: F, HL, BC (these are changed *before* jumping)
jump_table:
                ld      c,a
                ld      b,0
                add     hl,bc
                add     hl,bc
                jp      table_jump

;----------------------------------
; Generic routine that implements a search & jump table
; Entries in the table consist of (character, jump address) pairs.
; If the entry is not found, the routine will just RETurn.
;
; Input:   HL = address of search table
;          A  = item to search for
;          B  = number of entries in the table
; Changes: F, BC, HL
search_table:
                cp      (hl)
                inc     hl
                jr      z,table_jump
                inc     hl
                inc     hl
                djnz    search_table
                ret
table_jump:
                ld      c,(hl)
                inc     hl
                ld      h,(hl)
                ld      l,c
                jp      (hl)

;----------------------------------
; Read a mouse in a joystick port: four pin 8 edges via PSG R#15, each
; latching one nibble (X high/low, Y high/low) from R#14. The R#15 shadow
; is sampled first so that edge 1 is guaranteed to be a real bit flip.
; Input:   B = pin 8 mask for R#15 ($10 port 1 / $20 port 2)
;          C = R#14 input select    ($00 port 1 / $40 port 2)
; Output:  D = X offset, E = Y offset ($01/$01 when no mouse is connected)
; Changes: AF, DE, HL
mouse_read:
                di
                ld      a,b
                or      $40
                cpl
                ld      l,a
                ld      a,$0F
                out     (PSG_REGS),a
                in      a,(PSG_STAT)
                push    af              ; save current R#15 shadow
                and     l               ; keep kana LED, triggers, other port
                or      c
                ld      l,a             ; L = R#15 value with pin 8 low
                or      b
                ld      h,a             ; H = R#15 value with pin 8 high
                pop     af              ; A = original shadow
                and     b               ; test target pin 8 bit in shadow
                jr      nz,mouse_seq    ; pin8=1 -> start with L (bit flips to 0)
                                        ; pin8=0 -> swap L/H so we start with H
                ld      a,l
                ld      l,h
                ld      h,a
mouse_seq:
                ld      a,l
                call    mouse_edge      ; edge 1: strobe, count resets to 0,
                                        ; latch dx/dy, read = X high nibble
                add     a,a
                add     a,a
                add     a,a
                add     a,a
                ld      d,a
                ld      a,h
                call    mouse_edge      ; edge 2: count=1, read = X low
                or      d
                ld      d,a
                ld      a,l
                call    mouse_edge      ; edge 3: count=2, read = Y high
                add     a,a
                add     a,a
                add     a,a
                add     a,a
                ld      l,a             ; reuse L (its R#15 value no longer needed)
                ld      a,h
                call    mouse_edge      ; edge 4: count=3, read = Y low
                or      l
                ld      e,a
                ; The wire protocol reports positive offsets for left/up
                ; (msx.org Mouse/Trackball wiki); games expect the flipped
                ; sign, and this also maps $FF/$FF (no mouse) to $01/$01.
                ld      a,d
                neg
                ld      d,a
                ld      a,e
                neg
                ld      e,a
mouse_ok:
                ei
                ret

; Write A to PSG R#15, then read the next offset nibble from R#14.
mouse_edge:
                push    af
                ld      a,$0F
                out     (PSG_REGS),a
                pop     af
                out     (PSG_DATA),a
                ld      a,$0E
                out     (PSG_REGS),a
                in      a,(PSG_STAT)
                and     $0F
                ret

; Called from keyint on turboR builds.  Reads the MSX-MIDI USART status
; (i8251) and dispatches: RxRdy (bit 1) -> H_MDIN ($FF75), DSR wired to
; the i8254 timer IRQ line (bit 7) -> H_MDTM ($FF93).  Placed in the
; $0200 pool because the $0D89-$1BBF pool that hosts keyint is full.
        IF MODEL_MSX = MODEL_MSXTR
midi_dispatch:
                in      a,(MIDI_STAT)
                push    af
                and     $02
                call    nz,H_MDIN
                pop     af
                and     $80
                ret     z
                jp      H_MDTM
        ENDIF

; vim:ts=8:expandtab:filetype=z8a:syntax=z8a:
