{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка виведення кадру (ui/src/vy_out.pas).

  WritePbm пише PBM P4 - той самий формат, що внутрішній кадр, тож
  файл можна порівняти з еталоном через cmp. Модуль не мав перевірок.

  Перевіряємо те, на чому вже спіткнулися в golden-тесті:

    - WritePbm ВІДМОВЛЯЄТЬСЯ перезаписувати наявний файл;
    - при відмові вміст файлу не змінюється;
    - заголовок рівно 'P4' + LF + '<W> <H>' + LF;
    - розмір файлу = довжина заголовка + Length(Bits);
    - байти кадру пишуться дослівно.
}

program vy_out_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif} SysUtils, vy_frame, vy_out;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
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
procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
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
  Assign(Handle, Path);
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
  Close(Handle);
end;

procedure WriteAll(const Path: string; const Data: RawByteString);
var
  Handle: File;
begin
  Assign(Handle, Path);
  {$I-}
  Rewrite(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    Exit;
  if Length(Data) > 0 then
    BlockWrite(Handle, Data[1], Length(Data));
  Close(Handle);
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
  Check('свіжий файл пишеться без помилки', Err = '', Err);
  Check('файл створено', FileExists(Path));

  Data := ReadAll(Path);
  Header := 'P4' + #10 + '8 4' + #10;
  Check('заголовок P4 з розмірами',
    Copy(Data, 1, Length(Header)) = Header,
    '"' + Copy(Data, 1, 16) + '"');

  Check('розмір = заголовок + байти кадру',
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
  WriteAll(Path, 'НЕ ЧІПАТИ');

  FrameInit(F, 4, 4);
  Err := WritePbm(F, Path);
  Check('наявний файл не перезаписується', Err <> '', 'помилки не було');

  After := ReadAll(Path);
  { Джерело тепер у KOI8-U, і файл теж KOI8-U: звіряємо ті самі байти, без
    UTF8Encode і без мітки CP_UTF8 - інакше один бік перекодувався б. }
  Before := 'НЕ ЧІПАТИ';
  Check('вміст наявного файлу не змінено', BytesEqual(After, Before),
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
  { Пофарбуємо кілька точок, щоб байти не були всі нулі. }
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
  Check('байти кадру записані дослівно', Bad = 0, IntToStr(Bad));

  DeleteFile(Path);
end;

begin
  { Внутрішній текст самотесту - UTF-8. Локаль ранера дає
    CP_NONE, і тоді присвоєння літерала в RawByteString перекодовує байти, тож
    звірка з вмістом файлу хибно падає. Фіксуємо сторінку явно. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WriteLn('vy_out: самоперевірка');
  TestFreshWrite;
  TestRefusesOverwrite;
  TestBitsVerbatim;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('WSM_OUT_SELFTEST_OK');
  Halt(0);
end.
