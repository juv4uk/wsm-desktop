{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка виведення кадру (ui/src/vy_out.pas).

  WritePbm пише PBM P4 - той самий формат, що внутр╕шн╕й кадр, тож
  файл можна пор╕вняти з еталоном через cmp. Модуль не мав перев╕рок.

  Перев╕ря╓мо те, на чому вже сп╕ткнулися в golden-тест╕:

    - WritePbm В╤ДМОВЛЯ╢ТЬСЯ перезаписувати наявний файл;
    - при в╕дмов╕ вм╕ст файлу не зм╕ню╓ться;
    - заголовок р╕вно 'P4' + LF + '<W> <H>' + LF;
    - розм╕р файлу = довжина заголовка + Length(Bits);
    - байти кадру пишуться досл╕вно.
}

program vy_out_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif} SysUtils, vy_frame, vy_out;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

function TempPath(const Suffix: string): string;
begin
  Result := GetTempDir(False) + 'vy_out_selftest_' + Suffix;
end;

function ReadAll(const Path: string): RawByteString;
var
  Handle: File;
  Size: LongInt;
begin
  Result := '';
  AssignFile(Handle, Path);
  {$I-}
  Reset(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    Exit;
  Size := FileSize(Handle);
  if Size > 0 then
  begin
    SetLength(Result, Size);
    BlockRead(Handle, Result[1], Size);
  end;
  CloseFile(Handle);
end;

procedure WriteAll(const Path: string; const Data: RawByteString);
var
  Handle: File;
begin
  AssignFile(Handle, Path);
  {$I-}
  Rewrite(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    Exit;
  if Length(Data) > 0 then
    BlockWrite(Handle, Data[1], Length(Data));
  CloseFile(Handle);
end;

function BytesEqual(const A, B: RawByteString): Boolean;
var
  I: LongInt;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for I := 1 to Length(A) do
    if Byte(A[I]) <> Byte(B[I]) then
      Exit(False);
  Result := True;
end;

procedure TestFreshWrite;
var
  F: TFrame;
  Path, Err, Data, Header: string;
begin
  Path := TempPath('fresh.pbm');
  DeleteFile(Path);

  FrameInit(F, 8, 4);
  Err := WritePbm(F, Path);
  Check('св╕жий файл пишеться без помилки', Err = '', Err);
  Check('файл створено', FileExists(Path));

  Data := ReadAll(Path);
  Header := 'P4' + #10 + '8 4' + #10;
  Check('заголовок P4 з розм╕рами',
    Copy(Data, 1, Length(Header)) = Header,
    '"' + Copy(Data, 1, 16) + '"');

  Check('розм╕р = заголовок + байти кадру',
    Length(Data) = Length(Header) + Length(F.Bits),
    Format('%d проти %d', [Length(Data), Length(Header) + Length(F.Bits)]));

  DeleteFile(Path);
end;

procedure TestRefusesOverwrite;
var
  F: TFrame;
  Path, Err: string;
  Before, After: RawByteString;
begin
  Path := TempPath('exists.pbm');
  DeleteFile(Path);
  WriteAll(Path, 'НЕ Ч╤ПАТИ');

  FrameInit(F, 4, 4);
  Err := WritePbm(F, Path);
  Check('наявний файл не перезапису╓ться', Err <> '', 'помилки не було');

  After := ReadAll(Path);
  { Джерело тепер у KOI8-U, ╕ файл теж KOI8-U: зв╕ря╓мо т╕ сам╕ байти, без
    UTF8Encode ╕ без м╕тки CP_UTF8 - ╕накше один б╕к перекодувався б. }
  Before := 'НЕ Ч╤ПАТИ';
  Check('вм╕ст наявного файлу не зм╕нено', BytesEqual(After, Before),
    '"' + After + '"');

  DeleteFile(Path);
end;

procedure TestBitsVerbatim;
var
  F: TFrame;
  Path, Err, Data, Header: string;
  I, Bad: LongInt;
begin
  Path := TempPath('bits.pbm');
  DeleteFile(Path);

  FrameInit(F, 5, 3);
  { Пофарбу╓мо к╕лька точок, щоб байти не були вс╕ нул╕. }
  FrameSet(F, 0, 0, True);
  FrameSet(F, 4, 2, True);
  FrameSet(F, 2, 1, True);

  Err := WritePbm(F, Path);
  Check('кадр з точками пишеться без помилки', Err = '', Err);

  Data := ReadAll(Path);
  Header := 'P4' + #10 + '5 3' + #10;
  Bad := 0;
  for I := 1 to Length(F.Bits) do
    if Ord(Data[Length(Header) + I]) <> F.Bits[I - 1] then
      Inc(Bad);
  Check('байти кадру записан╕ досл╕вно', Bad = 0, IntToStr(Bad));

  DeleteFile(Path);
end;

begin
  { Внутр╕шн╕й текст самотесту - KOI8-U (л╕терали CP21866). Локаль ранера да╓
    CP_NONE, ╕ тод╕ присво╓ння л╕терала в RawByteString перекодову╓ байти, тож
    зв╕рка з вм╕стом файлу хибно пада╓. Ф╕ксу╓мо стор╕нку явно. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WriteLn('vy_out: самоперев╕рка');
  TestFreshWrite;
  TestRefusesOverwrite;
  TestBitsVerbatim;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('WSM_OUT_SELFTEST_OK');
  Halt(0);
end.
