{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: перевірка геометрії й формату при ініціалізації.
  Працює з масивом у пам'яті, відеокарти не торкається. }
program wsm_gop_init_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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

  { 1. Правильна поверхня: 10x10, 4 байти на піксель, RGB. }
  R := WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 10, 4, WSM_GOP_PIXEL_RGB);
  Check(R = WSM_GOP_STATUS_OK, 'правильна поверхня -> OK');
  Check(S.Ready = 1, 'правильна поверхня готова');
  Check((S.ClipRight = 10) and (S.ClipBottom = 10), 'область дорівнює розміру');

  { 2. Немає буфера. }
  R := WsmGopSurfaceInit(S, nil, SizeOf(Buf), 10, 10, 10, 4, WSM_GOP_PIXEL_RGB);
  Check(R = WSM_GOP_STATUS_NULL_BUFFER, 'nil буфер -> NULL_BUFFER');
  Check(S.Ready = 0, 'після відмови поверхня не готова');

  { 3. Погана геометрія. }
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 0, 10, 10, 4, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_BAD_GEOMETRY, 'ширина 0 -> BAD_GEOMETRY');
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 0, 10, 4, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_BAD_GEOMETRY, 'висота 0 -> BAD_GEOMETRY');
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 9, 4, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_BAD_GEOMETRY, 'крок менший за ширину -> BAD_GEOMETRY');

  { 4. Непідтримуваний формат. }
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 10, 2, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_UNSUPPORTED_FORMAT, '2 байти на піксель -> UNSUPPORTED_FORMAT');
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 10, 5, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_UNSUPPORTED_FORMAT, '5 байтів на піксель -> UNSUPPORTED_FORMAT');
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 10, 4, 9)
    = WSM_GOP_STATUS_UNSUPPORTED_FORMAT, 'невідомий формат пікселя -> UNSUPPORTED_FORMAT');

  { 5. Буфер коротший за потрібне. }
  Check(WsmGopSurfaceInit(S, @Buf[0], 100, 10, 10, 10, 4, WSM_GOP_PIXEL_RGB)
    = WSM_GOP_STATUS_SHORT_BUFFER, 'закороткий буфер -> SHORT_BUFFER');

  { 6. Stride is in pixels: 12 * 4 bytes * 10 rows = 480 bytes.
       Verify the exact lower boundary before accepting the full buffer. }
  Check(WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf) - 1, 10, 10, 12, 4, WSM_GOP_PIXEL_BGR)
    = WSM_GOP_STATUS_SHORT_BUFFER, 'крок 12 при 479 байтах -> SHORT_BUFFER');
  R := WsmGopSurfaceInit(S, @Buf[0], SizeOf(Buf), 10, 10, 12, 4, WSM_GOP_PIXEL_BGR);
  Check(R = WSM_GOP_STATUS_OK, 'крок 12 при буфері 480 -> OK');
  Check(S.Stride = 12, 'крок збережено');
  Check(S.PixelFormat = WSM_GOP_PIXEL_BGR, 'формат BGR збережено');

  WriteLn('wsm.gop_surface init selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
