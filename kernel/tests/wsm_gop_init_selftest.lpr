{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: перев╕рка геометр╕╖ й формату при ╕н╕ц╕ал╕зац╕╖.
  Працю╓ з масивом у пам'ят╕, в╕деокарти не торка╓ться. }
program wsm_gop_init_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm.gop_surface;

var
  Failures: LongInt;
  Buf: array[0..479] of Byte;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

var
  S: TWsmGopSurface;
  R: Byte;
begin
  Failures := 0;

  { 1. Правильна поверхня: 10x10, 4 байти на п╕ксель, RGB. }
  R := WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 10, 4, WSM_GOP_PIXEL_RGB);
  Check(R = WSM_GOP_STATUS_OK, #$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$2D#$3E' OK');
  Check(S.Ready = 1, #$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$C7#$CF#$D4#$CF#$D7#$C1);
  Check((S.ClipRight = 10) and (S.ClipBottom = 10), #$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5);

  { 2. Нема╓ буфера. }
  R := WsmGopSurfaceInit(S, nil, SizeOf(Buf), 10, 10, 10, 4, WSM_GOP_PIXEL_RGB);
  Check(R = WSM_GOP_STATUS_NULL_BUFFER, 'nil '#$C2#$D5#$C6#$C5#$D2' '#$2D#$3E' NULL_BUFFER');
  Check(S.Ready = 0, #$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$CE#$C5' '#$C7#$CF#$D4#$CF#$D7#$C1);

  { 3. Погана геометр╕я. }
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 0, 10, 10, 4, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_BAD_GEOMETRY, #$DB#$C9#$D2#$C9#$CE#$C1' 0 '#$2D#$3E' BAD_GEOMETRY');
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 0, 10, 4, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_BAD_GEOMETRY, #$D7#$C9#$D3#$CF#$D4#$C1' 0 '#$2D#$3E' BAD_GEOMETRY');
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 9, 4, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_BAD_GEOMETRY, #$CB#$D2#$CF#$CB' '#$CD#$C5#$CE#$DB#$C9#$CA' '#$DA#$C1' '#$DB#$C9#$D2#$C9#$CE#$D5' '#$2D#$3E' BAD_GEOMETRY');

  { 4. Неп╕дтримуваний формат. }
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 10, 2, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_UNSUPPORTED_FORMAT, '2 '#$C2#$C1#$CA#$D4#$C9' '#$CE#$C1' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$2D#$3E' UNSUPPORTED_FORMAT');
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 10, 5, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_UNSUPPORTED_FORMAT, '5 '#$C2#$C1#$CA#$D4#$A6#$D7' '#$CE#$C1' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$2D#$3E' UNSUPPORTED_FORMAT');
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 10, 4, 9)
    = WSM_GOP_STATUS_UNSUPPORTED_FORMAT, #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$C6#$CF#$D2#$CD#$C1#$D4' '#$D0#$A6#$CB#$D3#$C5#$CC#$D1' '#$2D#$3E' UNSUPPORTED_FORMAT');

  { 5. Буфер коротший за потр╕бне. }
  Check(WsmGopSurfaceInit(S, @Buf[0], 100, 10, 10, 10, 4, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_SHORT_BUFFER, #$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$C2#$D5#$C6#$C5#$D2' '#$2D#$3E' SHORT_BUFFER');

  { 6. Stride is in pixels: 12 * 4 bytes * 10 rows = 480 bytes.
       Verify the exact lower boundary before accepting the full buffer. }
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf) - 1, 10, 10, 12, 4, WSM_GOP_PIXEL_BGR)
    = WSM_GOP_STATUS_SHORT_BUFFER, #$CB#$D2#$CF#$CB' 12 '#$D0#$D2#$C9' 479 '#$C2#$C1#$CA#$D4#$C1#$C8' '#$2D#$3E' SHORT_BUFFER');
  R := WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 12, 4, WSM_GOP_PIXEL_BGR);
  Check(R = WSM_GOP_STATUS_OK, #$CB#$D2#$CF#$CB' 12 '#$D0#$D2#$C9' '#$C2#$D5#$C6#$C5#$D2#$A6' 480 '#$2D#$3E' OK');
  Check(S.Stride = 12, #$CB#$D2#$CF#$CB' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF);
  Check(S.PixelFormat = WSM_GOP_PIXEL_BGR, #$C6#$CF#$D2#$CD#$C1#$D4' BGR '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF);

  WriteLn('wsm.gop_surface init selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
