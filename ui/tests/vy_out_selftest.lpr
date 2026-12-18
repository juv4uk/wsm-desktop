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

{$mode objfpc}{$H+}{$codepage UTF8}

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

procedure WriteAll(const Path: string; const Data: string);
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

procedure TestFreshWrite;
var
  F: TFrame;
  Path, Err, Data, Header: string;
begin
  Path := TempPath('fresh.pbm');
  DeleteFile(Path);

  FrameInit(F, 8, 4);
  Err := WritePbm(F, Path);
  Check(#$D3#$D7#$A6#$D6#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$D0#$C9#$DB#$C5#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', Err = '', Err);
  Check(#$C6#$C1#$CA#$CC' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', FileExists(Path));

  Data := ReadAll(Path);
  Header := 'P4' + #10 + '8 4' + #10;
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' P4 '#$DA' '#$D2#$CF#$DA#$CD#$A6#$D2#$C1#$CD#$C9'',
    Copy(Data, 1, Length(Header)) = Header,
    '"' + Copy(Data, 1, 16) + '"');

  Check(#$D2#$CF#$DA#$CD#$A6#$D2' = '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' + '#$C2#$C1#$CA#$D4#$C9' '#$CB#$C1#$C4#$D2#$D5'',
    Length(Data) = Length(Header) + Length(F.Bits),
    Format('%d '#$D0#$D2#$CF#$D4#$C9' %d', [Length(Data), Length(Header) + Length(F.Bits)]));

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
  WriteAll(Path, #$EE#$E5' '#$FE#$B6#$F0#$E1#$F4#$E9'');

  FrameInit(F, 4, 4);
  Err := WritePbm(F, Path);
  Check(#$CE#$C1#$D1#$D7#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  After := ReadAll(Path);
  Before := UTF8Encode(#$EE#$E5' '#$FE#$B6#$F0#$E1#$F4#$E9'');
  { Пор╕вню╓мо байти: п╕д LANG=C рядки перекодовуються ╕ гублять л╕тери. }
  SetCodePage(After, CP_UTF8, False);
  SetCodePage(Before, CP_UTF8, False);
  Check(#$D7#$CD#$A6#$D3#$D4' '#$CE#$C1#$D1#$D7#$CE#$CF#$C7#$CF' '#$C6#$C1#$CA#$CC#$D5' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF'', After = Before,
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
  Check(#$CB#$C1#$C4#$D2' '#$DA' '#$D4#$CF#$DE#$CB#$C1#$CD#$C9' '#$D0#$C9#$DB#$C5#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', Err = '', Err);

  Data := ReadAll(Path);
  Header := 'P4' + #10 + '5 3' + #10;
  Bad := 0;
  for I := 1 to Length(F.Bits) do
    if Ord(Data[Length(Header) + I]) <> F.Bits[I - 1] then
      Inc(Bad);
  Check(#$C2#$C1#$CA#$D4#$C9' '#$CB#$C1#$C4#$D2#$D5' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$A6' '#$C4#$CF#$D3#$CC#$A6#$D7#$CE#$CF'', Bad = 0, IntToStr(Bad));

  DeleteFile(Path);
end;

begin
  WriteLn('vy_out: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
  TestFreshWrite;
  TestRefusesOverwrite;
  TestBitsVerbatim;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn('WSM_OUT_SELFTEST_OK');
  Halt(0);
end.
