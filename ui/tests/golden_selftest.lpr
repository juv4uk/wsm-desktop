{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Еталонні кадри й розбір аргументів Вишні (M0-M6), чистий FPC (замість tests/test_ui_m0.py).

  Запуск: golden_selftest <vyshnia-m0> <каталог ui> <тимчасовий каталог>
  Кадри `empty` і `rect` відтворюються тут незалежно за описом формату PBM, а не за кодом
  Вишні, тож еталон не збігається з програмою лише тому, що його з неї отримали.
}
program golden_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, Process;

const
  W = 120;
  H = 80;
  Gray25: array[0..7] of Byte = ($88, $22, $88, $22, $88, $22, $88, $22);

var
  Exe, Ui, Tmp: string;
  Fails, Total: LongInt;

procedure Check(const Name: UnicodeString; Ok: Boolean);
begin
  Inc(Total);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

function ReadAll(const Path: string): string;
var
  F: TFileStream;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

procedure WriteAll(const Path, Data: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(Data) > 0 then
      F.WriteBuffer(Data[1], Length(Data));
  finally
    F.Free;
  end;
end;

{ Запускає Вишню; повертає код виходу, а stdout кладе в Output. }
function Run(const Args: array of string; out Output: string): LongInt;
var
  P: TProcess;
  I: LongInt;
  Buf: array[0..4095] of Byte;
  N: LongInt;
  S: TMemoryStream;
begin
  P := TProcess.Create(nil);
  S := TMemoryStream.Create;
  try
    P.Executable := Exe;
    for I := 0 to High(Args) do
      P.Parameters.Add(Args[I]);
    P.CurrentDirectory := Tmp;
    P.Options := [poUsePipes, poStderrToOutput];
    P.Execute;
    repeat
      N := P.Output.Read(Buf, SizeOf(Buf));
      if N > 0 then
        S.WriteBuffer(Buf, N);
    until N <= 0;
    P.WaitOnExit;
    { 3.2.2: код у ExitStatus, а ExitCode дає 0; 3.3.1: ExitStatus це сирий стан wait. }
    {$IF FPC_FULLVERSION >= 30300}
    Result := P.ExitCode;
    if (Result = 0) and (P.ExitStatus <> 0) then
      Result := -1;
    {$ELSE}
    Result := P.ExitStatus;
    {$ENDIF}
    SetLength(Output, S.Size);
    if S.Size > 0 then
    begin
      S.Position := 0;
      S.ReadBuffer(Output[1], S.Size);
    end;
  finally
    S.Free;
    P.Free;
  end;
end;

function Code(const Args: array of string): LongInt;
var
  O: string;
begin
  Result := Run(Args, O);
end;


{ PBM P4 за описом: старший біт байта це лівий піксель, 1 = чорний. }
function PbmFrom(const Grid: array of Byte): string;
var
  Stride, X, Y: LongInt;
  Line: string;
begin
  Stride := (W + 7) div 8;
  Result := 'P4' + #10 + IntToStr(W) + ' ' + IntToStr(H) + #10;
  for Y := 0 to H - 1 do
  begin
    SetLength(Line, Stride);
    FillChar(Line[1], Stride, 0);
    for X := 0 to W - 1 do
      if Grid[Y * W + X] <> 0 then
        Line[(X shr 3) + 1] := Chr(Ord(Line[(X shr 3) + 1]) or ($80 shr (X and 7)));
    Result := Result + Line;
  end;
end;

function ReferenceEmpty: string;
var
  G: array of Byte;
begin
  SetLength(G, W * H);
  FillChar(G[0], W * H, 0);
  Result := PbmFrom(G);
end;

function ReferenceRect: string;
var
  G: array of Byte;
  X, Y: LongInt;
begin
  SetLength(G, W * H);
  FillChar(G[0], W * H, 0);
  for Y := 16 to 63 do
    for X := 20 to 99 do
      G[Y * W + X] := (Gray25[Y and 7] shr (7 - (X and 7))) and 1;
  for X := 20 to 99 do
  begin
    G[16 * W + X] := 1;
    G[63 * W + X] := 1;
  end;
  for Y := 16 to 63 do
  begin
    G[Y * W + 20] := 1;
    G[Y * W + 99] := 1;
  end;
  Result := PbmFrom(G);
end;

function Exp(const Name: string): string;
begin
  Result := ReadAll(IncludeTrailingPathDelimiter(Ui) + 'expected' + PathDelim + Name);
end;

function TmpFile(const Name: string): string;
begin
  Result := IncludeTrailingPathDelimiter(Tmp) + Name;
end;

procedure Scenes;
const
  Names: array[0..2] of string = ('empty', 'rect', 'desktop');
var
  I, Rc: LongInt;
  Header, Data, Out_: string;
begin
  Header := 'P4' + #10 + IntToStr(W) + ' ' + IntToStr(H) + #10;
  for I := 0 to High(Names) do
  begin
    Data := Exp('m0-' + Names[I] + '.pbm');
    Check('еталон m0-' + Names[I] + ' має правильний заголовок і розмір',
          (Copy(Data, 1, Length(Header)) = Header) and
          (Length(Data) = Length(Header) + ((W + 7) div 8) * H));
    Out_ := TmpFile(Names[I] + '.pbm');
    DeleteFile(Out_);
    Rc := Code(['--scene', Names[I], '--pbm', Out_]);
    Check('сцена ' + Names[I] + ' збігається з еталоном', (Rc = 0) and (ReadAll(Out_) = Data));
  end;
  Check('empty збігається з незалежним еталоном', Exp('m0-empty.pbm') = ReferenceEmpty);
  Check('rect збігається з незалежним еталоном', Exp('m0-rect.pbm') = ReferenceRect);
end;

procedure Replays;
const
  Names: array[0..5] of string = ('m1-drag', 'm1-max', 'm2-keys', 'm3-dock', 'm4-showcase', 'm5-menu');
var
  I, Rc: LongInt;
  Out_, O: string;
  Show: Boolean;
begin
  for I := 0 to High(Names) do
  begin
    Out_ := TmpFile(Names[I] + '.pbm');
    DeleteFile(Out_);
    Show := (Names[I] = 'm4-showcase') or (Names[I] = 'm5-menu');
    if Show then
      Rc := Run(['--replay', IncludeTrailingPathDelimiter(Ui) + 'expected' + PathDelim + Names[I] + '.replay',
                 '--showcase', '--pbm', Out_], O)
    else
      Rc := Run(['--replay', IncludeTrailingPathDelimiter(Ui) + 'expected' + PathDelim + Names[I] + '.replay',
                 '--pbm', Out_], O);
    Check('сеанс ' + Names[I] + ' збігається з еталоном', (Rc = 0) and (ReadAll(Out_) = Exp(Names[I] + '.pbm')));
  end;
end;

procedure Differences;
var
  Start, Drag, Maxed, Keys, Dock, Show, Menu: string;
begin
  Start := Exp('m0-desktop.pbm');
  Drag := Exp('m1-drag.pbm');
  Maxed := Exp('m1-max.pbm');
  Keys := Exp('m2-keys.pbm');
  Dock := Exp('m3-dock.pbm');
  Show := Exp('m4-showcase.pbm');
  Menu := Exp('m5-menu.pbm');
  Check('сеанси справді змінюють кадр і відрізняються один від одного',
        (Length(Drag) = Length(Start)) and (Length(Maxed) = Length(Start)) and (Length(Keys) = Length(Start)) and
        (Length(Dock) = Length(Start)) and (Drag <> Start) and (Maxed <> Start) and (Maxed <> Drag) and
        (Keys <> Start) and (Keys <> Maxed) and (Dock <> Start) and (Dock <> Keys));
  Check('кадр показу має інший розмір, меню щось додає до нього',
        (Length(Show) <> Length(Start)) and (Length(Menu) = Length(Show)) and (Menu <> Show));
end;

function LineCount(const S: string): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if S[I] = #10 then
      Inc(Result);
end;

procedure Misc;
var
  O, O2, Out_: string;
  Rc: LongInt;
begin
  Out_ := TmpFile('cells.pbm');
  DeleteFile(Out_);
  Rc := Code(['--scene', 'cells', '--pbm', Out_]);
  Check('сцена cells збігається з еталоном', (Rc = 0) and (ReadAll(Out_) = Exp('m6-cells.pbm')));
  { Стартовий стіл ядра: kernel/run-qemu порівнює з цим файлом знімок екрана. }
  Out_ := TmpFile('boot.pbm');
  DeleteFile(Out_);
  Rc := Code(['--scene', 'boot', '--pbm', Out_]);
  Check('стартовий стіл ядра збігається з еталоном', (Rc = 0) and (ReadAll(Out_) = Exp('kernel-boot.pbm')));
  { Той самий стіл на Full HD: кадр x2, з ним і порівнюється екран у QEMU. }
  Out_ := TmpFile('boot2x.pbm');
  DeleteFile(Out_);
  Rc := Code(['--scene', 'boot', '--scale', '2', '--pbm', Out_]);
  Check('стартовий стіл ядра x2 збігається з еталоном', (Rc = 0) and (ReadAll(Out_) = Exp('kernel-boot-2x.pbm')));
  Out_ := TmpFile('specimen.pbm');
  DeleteFile(Out_);
  Rc := Code(['--scene', 'specimen', '--pbm', Out_]);
  Check('сцена specimen збігається з еталоном', (Rc = 0) and (ReadAll(Out_) = Exp('m4-specimen.pbm')));

  WriteAll(TmpFile('quit.replay'), 'k ctrl+alt+del' + #10 + 'k shift+tab' + #10 + 'k enter' + #10 + 'це не подія' + #10);
  { DeleteFile обов'язковий: vyshnia-m0 відмовляється перезаписувати
    наявний --pbm, тому без нього ДРУГИЙ прогін у тому ж каталозі падає.
    Сусідні кейси (cells, specimen) це вже роблять. }
  DeleteFile(TmpFile('quit.pbm'));
  Check('"вийти" з вікна "Увага" зупиняє сеанс',
        Code(['--replay', TmpFile('quit.replay'), '--showcase', '--pbm', TmpFile('quit.pbm')]) = 0);
  WriteAll(TmpFile('no-quit.replay'), 'k alt+f4' + #10 + 'це не подія' + #10);
  Check('без виходу сміття в сеансі дає помилку',
        Code(['--replay', TmpFile('no-quit.replay'), '--showcase']) = 1);

  WriteAll(TmpFile('bad-key.replay'), 'k ctrl+щ' + #10);
  Rc := Run(['--replay', TmpFile('bad-key.replay')], O);
  Check('невідома клавіша відхиляється з поясненням', (Rc = 1) and (Pos('невідома клавіша', O) > 0));

  Check('--journal без файлу дає код 2', Code(['--journal']) = 2);
  WriteAll(TmpFile('bad.replay'), 'm 1' + #10);
  Check('сеанс з поганим рядком відхиляється', Code(['--replay', TmpFile('bad.replay')]) = 1);
  Check('неіснуючий сеанс відхиляється', Code(['--replay', TmpFile('nope.replay')]) = 1);

  WriteAll(TmpFile('keep.pbm'), 'keep');
  Rc := Code(['--scene', 'empty', '--pbm', TmpFile('keep.pbm')]);
  Check('наявний вихідний файл не перезаписується', (Rc = 1) and (ReadAll(TmpFile('keep.pbm')) = 'keep'));

  Check('невідома сцена дає код 2', Code(['--scene', 'nope']) = 2);
  Check('невідомий параметр дає код 2', Code(['--bogus']) = 2);

  Run(['--ascii'], O);
  Run(['--ascii'], O2);
  Check('вивід у термінал детермінований і має H/2 рядків',
        (O = O2) and (O <> '') and (LineCount(O) = H div 2));
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  { Цей самотест не має режиму --selftest: він міряє еталонні кадри проти
    зібраної Вишні, тож без трьох аргументів не перевіряє нічого. Тому
    кажемо не лише «використання», а й те, як його кличуть запускачі
    (ціль selftest у ui/Makefile і крок «Golden frames» у ui-core.yml). }
  if ParamCount < 3 then
  begin
    WriteLn(StdErr, 'використання: golden_selftest <vyshnia-m0> <каталог ui> <тимчасовий каталог>');
    WriteLn(StdErr, 'Режиму --selftest немає: так його кличуть ui/Makefile і ui-core.yml:');
    WriteLn(StdErr, '  ui/build/golden-selftest ui/build/vyshnia-m0 ui ui/build/golden-tmp');
    Halt(2);
  end;
  Exe := ExpandFileName(ParamStr(1));
  Ui := ExpandFileName(ParamStr(2));
  Tmp := ExpandFileName(ParamStr(3));
  ForceDirectories(Tmp);
  Scenes;
  Replays;
  Differences;
  Misc;
  if Fails = 0 then
  begin
    WriteLn('GOLDEN_SELFTEST_OK (', Total, ' перевірок)');
    Halt(0);
  end;
  WriteLn('GOLDEN_SELFTEST_FAIL: ', Fails, ' з ', Total);
  Halt(1);
end.
