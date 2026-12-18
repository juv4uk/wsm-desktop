{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  В╕д зал╕за до опису Guix (ADR 0028): як╕ модул╕ ядра потр╕бн╕, щоб система завантажилась на ц╕й
  машин╕, ╕ текст hardware.scm, який ╖х назива╓.

  Джерела лише в╕д самого ядра й Guix, жодних зовн╕шн╕х утил╕т:
  - /sys/bus/(pci|usb|virtio)/devices/*/modalias: ядро саме каже, як назива╓ться пристр╕й;
  - modules.alias ╕з бази модул╕в Guix (linux-module-database): як╕ модул╕ в╕дпов╕дають якому modalias;
  - modules.builtin: що вбудовано в ядро й у initrd не потр╕бне.
  До initrd беруться лише пристро╖, без яких кореневу систему не п╕дняти: накопичувач╕ (клас 01),
  USB-контролери (0c03), USB-накопичувач╕ й клав╕атури, virtio-блок. Мережу, граф╕ку, звук ядро
  п╕двантажить саме вже з коренево╖ системи. Залежност╕ модул╕в розкрива╓ сам Guix.

  Модуль лише чита╓ файли; н╕чого не запуска╓ й не пише.
}
unit vy_hw_modules;

{$mode objfpc}{$H+}

interface

type
  THwModList = array of string;

{ Зб╕г за зразком, як fnmatch ядра: * ? [наб╕р] [!наб╕р]. }
function HwFnMatch(const Pat, S: string): Boolean;

{ Чи потр╕бен цей пристр╕й у initrd. }
function HwInitrdWanted(const Modalias: string): Boolean;

{ Модалиаси пристро╖в ╕з <Root>/sys/bus/(pci|usb|virtio)/devices; порядок ╕ повтори як ╓. }
function HwCollectModaliases(const Root: string): THwModList;

{ Модул╕ для initrd: ус╕ модул╕ з AliasText, що в╕дпов╕дають потр╕бним пристроям, без вбудованих
  (BuiltinText). Впорядковано, без повтор╕в. }
function HwModulesFor(const Modaliases: THwModList; const AliasText, BuiltinText: string): THwModList;

{ Каталог бази модул╕в (де лежить modules.alias) п╕д Root; '' якщо не знайдено.
  Якщо рел╕з ядра нев╕домий, перев╕ряються п╕дкаталоги, доки не знайдеться база з modules.alias. }
function HwFindModuleDb(const Root: string; out Dir: string): Boolean;

{ В╕дбиток зал╕за: FNV-1a 64 в╕д впорядкованих ун╕кальних modalias PCI/USB/virtio (ш╕стнадцятково).
  Однаков╕ модел╕ дають однаковий в╕дбиток; р╕зна рев╕з╕я плати чи диск дають ╕нший. }
function HwFingerprint(const Modaliases: THwModList): string;

{ uefi, якщо ядро показало /sys/firmware/efi; ╕накше bios; якщо нема╓ й /sys/firmware, то unknown. }
function HwBootMode(const Root: string): string;

{ Уся дорога: sys + база модул╕в -> текст hardware.scm. Err не порожн╕й, якщо бази модул╕в нема╓
  (тод╕ текст не поверта╓ться: список без бази був би вгаданий). }
function HwBuildScheme(const Root: string; out Text, Err: string): Boolean;

{ Текст hardware.scm: модуль Guile з даними, який operating-system може п╕дключити. }
function HwRenderScheme(const BootMode: string; const Modules: THwModList;
  const Fingerprint, DbNote: string): string;

implementation

uses
  SysUtils, Classes;

function HwFnMatch(const Pat, S: string): Boolean;
var
  P, I, StarP, StarI: LongInt;

  { Зб╕г одного символа з набором, що почина╓ться на Pat[P] = '['; поверта╓ позиц╕ю п╕сля ']'. }
  function SetMatch(var Pos: LongInt; C: Char): Boolean;
  var
    Neg, Hit, Closed, HasItem: Boolean;
    Lo, Hi: Char;
  begin
    Inc(Pos);
    Neg := (Pos <= Length(Pat)) and ((Pat[Pos] = '!') or (Pat[Pos] = '^'));
    if Neg then
      Inc(Pos);
    Hit := False;
    HasItem := False;
    while (Pos <= Length(Pat)) and (Pat[Pos] <> ']') do
    begin
      HasItem := True;
      Lo := Pat[Pos];
      if (Pos + 2 <= Length(Pat)) and (Pat[Pos + 1] = '-') and (Pat[Pos + 2] <> ']') then
      begin
        Hi := Pat[Pos + 2];
        if (C >= Lo) and (C <= Hi) then
          Hit := True;
        Inc(Pos, 3);
      end
      else
      begin
        if C = Lo then
          Hit := True;
        Inc(Pos);
      end;
    end;
    Closed := Pos <= Length(Pat);
    if Closed then
      Inc(Pos);     { ']' }
    { An unterminated or empty character class is malformed, never a match. }
    Result := Closed and HasItem and (Hit <> Neg);
  end;

var
  NextP: LongInt;
  Ok: Boolean;
begin
  P := 1;
  I := 1;
  StarP := 0;
  StarI := 0;
  while I <= Length(S) do
  begin
    Ok := False;
    NextP := P;
    if P <= Length(Pat) then
    begin
      case Pat[P] of
        '*':
          begin
            StarP := P;
            StarI := I;
            Inc(P);
            Continue;
          end;
        '?':
          begin
            Ok := True;
            NextP := P + 1;
          end;
        '[':
          begin
            NextP := P;
            Ok := SetMatch(NextP, S[I]);
          end;
      else
        Ok := Pat[P] = S[I];
        NextP := P + 1;
      end;
    end;
    if Ok then
    begin
      P := NextP;
      Inc(I);
    end
    else if StarP > 0 then
    begin
      P := StarP + 1;
      Inc(StarI);
      I := StarI;
    end
    else
      Exit(False);
  end;
  while (P <= Length(Pat)) and (Pat[P] = '*') do
    Inc(P);
  Result := P > Length(Pat);
end;

{ Значення п╕сля ключа в modalias, два символи: pci:...bc01sc06, usb:...ic08isc06. }
function TwoAfter(const S, Key: string): string;
var
  P, I: LongInt;
begin
  Result := '';
  if (Key = '') or (Length(S) < Length(Key)) then
    Exit;
  P := 0;
  { Hex-ID виробника/пристрою теж може м╕стити "bc"; потр╕бен маркер ╕з хвоста. }
  for I := 1 to Length(S) - Length(Key) + 1 do
    if Copy(S, I, Length(Key)) = Key then
      P := I;
  if P > 0 then
    Result := Copy(S, P + Length(Key), 2);
end;

function HwInitrdWanted(const Modalias: string): Boolean;
var
  Base, Sub: string;
begin
  Result := False;
  if Copy(Modalias, 1, 4) = 'pci:' then
  begin
    Base := UpperCase(TwoAfter(Modalias, 'bc'));
    Sub := UpperCase(TwoAfter(Modalias, 'sc'));
    Result := (Base = '01') or ((Base = '0C') and (Sub = '03'));
  end
  else if Copy(Modalias, 1, 4) = 'usb:' then
  begin
    { ╕нтерфейс: ic08 накопичувач, ic03 HID (клав╕атура для пароля диска) }
    Base := UpperCase(TwoAfter(Modalias, 'ic'));
    Result := (Base = '08') or (Base = '03');
  end
  else if Copy(Modalias, 1, 7) = 'virtio:' then
    { d00000002 блок, d00000009 9p }
    Result := (Pos('d00000002v', Modalias) = 8) or (Pos('d00000009v', Modalias) = 8);
end;

{ Чита╓ блоками: у sysfs ╕ procfs розм╕р файла в метаданих не в╕дпов╕да╓ вм╕сту (звичайно 4096). }
function ReadWhole(const Path: string): string;
var
  F: TFileStream;
  Buf: array[0..65535] of Byte;
  N, Len: LongInt;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      repeat
        N := F.Read(Buf, SizeOf(Buf));
        if N > 0 then
        begin
          Len := Length(Result);
          SetLength(Result, Len + N);
          Move(Buf[0], Result[Len + 1], N);
        end;
      until N <= 0;
    finally
      F.Free;
    end;
  except
    Result := '';
  end;
end;

function FirstLineOf(const S: string): string;
var
  P: LongInt;
begin
  P := Pos(#10, S);
  if P > 0 then
    Result := Trim(Copy(S, 1, P - 1))
  else
    Result := Trim(S);
end;

function HwCollectModaliases(const Root: string): THwModList;
const
  Buses: array[0..2] of string = ('pci', 'usb', 'virtio');
var
  B, N: LongInt;
  SR: TSearchRec;
  Dir, M: string;
begin
  Result := nil;
  N := 0;
  for B := 0 to High(Buses) do
  begin
    Dir := Root + '/sys/bus/' + Buses[B] + '/devices';
    if FindFirst(Dir + '/*', faAnyFile, SR) = 0 then
    begin
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then
          Continue;
        M := FirstLineOf(ReadWhole(Dir + '/' + SR.Name + '/modalias'));
        if M <> '' then
        begin
          SetLength(Result, N + 1);
          Result[N] := M;
          Inc(N);
        end;
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
  end;
end;

function ModuleName(const BuiltinPath: string): string;
var
  I: LongInt;
begin
  Result := BuiltinPath;
  I := LastDelimiter('/', Result);
  if I > 0 then
    Result := Copy(Result, I + 1, Length(Result));
  I := Pos('.ko', Result);
  if I > 0 then
    Result := Copy(Result, 1, I - 1);
  Result := StringReplace(Result, '-', '_', [rfReplaceAll]);
end;

function HwModulesFor(const Modaliases: THwModList; const AliasText, BuiltinText: string): THwModList;
var
  Lines, Builtin, Out_, Wanted: TStringList;
  I, J, P, Q: LongInt;
  L, Pat, Mod_: string;
begin
  Result := nil;
  Lines := TStringList.Create;
  Builtin := TStringList.Create;
  Out_ := TStringList.Create;
  Wanted := TStringList.Create;
  try
    Builtin.Sorted := True;
    Builtin.Duplicates := dupIgnore;
    Out_.Sorted := True;
    Out_.Duplicates := dupIgnore;
    Wanted.Sorted := True;
    Wanted.Duplicates := dupIgnore;
    Lines.Text := BuiltinText;
    for I := 0 to Lines.Count - 1 do
      if Trim(Lines[I]) <> '' then
        Builtin.Add(ModuleName(Trim(Lines[I])));
    for I := 0 to High(Modaliases) do
      if HwInitrdWanted(Modaliases[I]) then
        Wanted.Add(Modaliases[I]);
    if Wanted.Count = 0 then
      Exit;
    Lines.Text := AliasText;
    for I := 0 to Lines.Count - 1 do
    begin
      L := Trim(Lines[I]);
      if Copy(L, 1, 6) <> 'alias ' then
        Continue;
      P := 7;
      Q := P;
      while (Q <= Length(L)) and (L[Q] <> ' ') do
        Inc(Q);
      Pat := Copy(L, P, Q - P);
      Mod_ := Trim(Copy(L, Q + 1, Length(L)));
      if (Pat = '') or (Mod_ = '') then
        Continue;
      { лише псевдон╕ми шин, що нас ц╕кавлять }
      if (Copy(Pat, 1, 4) <> 'pci:') and (Copy(Pat, 1, 4) <> 'usb:') and (Copy(Pat, 1, 7) <> 'virtio:') then
        Continue;
      if Builtin.IndexOf(StringReplace(Mod_, '-', '_', [rfReplaceAll])) >= 0 then
        Continue;
      for J := 0 to Wanted.Count - 1 do
        if HwFnMatch(Pat, Wanted[J]) then
        begin
          Out_.Add(StringReplace(Mod_, '-', '_', [rfReplaceAll]));
          Break;
        end;
    end;
    SetLength(Result, Out_.Count);
    for I := 0 to Out_.Count - 1 do
      Result[I] := Out_[I];
  finally
    Wanted.Free;
    Out_.Free;
    Builtin.Free;
    Lines.Free;
  end;
end;

function ModuleDbSubdir(const Dir: string): string;
var
  SR: TSearchRec;
  Candidate: string;
begin
  Result := '';
  if not DirectoryExists(Dir) then
    Exit;
  if FindFirst(Dir + '/*', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') then
          Continue;
        Candidate := Dir + '/' + SR.Name;
        if DirectoryExists(Candidate) and FileExists(Candidate + '/modules.alias') then
        begin
          Result := Candidate;
          Exit;
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
end;

function HwFindModuleDb(const Root: string; out Dir: string): Boolean;
const
  Bases: array[0..4] of string = (
    '/run/booted-system/profile/lib/modules',
    '/run/booted-system/kernel/lib/modules',
    '/run/current-system/profile/lib/modules',
    '/run/current-system/kernel/lib/modules',
    '/lib/modules');
var
  I: LongInt;
  Sub: string;
begin
  Dir := '';
  for I := 0 to High(Bases) do
  begin
    Sub := ModuleDbSubdir(Root + Bases[I]);
    if Sub <> '' then
    begin
      Dir := Sub;
      Exit(True);
    end;
  end;
  Result := False;
end;

function HwFingerprint(const Modaliases: THwModList): string;
var
  L: TStringList;
  I, K: LongInt;
  H: QWord;
begin
  L := TStringList.Create;
  try
    L.Sorted := True;
    L.Duplicates := dupIgnore;
    for I := 0 to High(Modaliases) do
      L.Add(Modaliases[I]);
    H := QWord($CBF29CE484222325);
    for I := 0 to L.Count - 1 do
    begin
      for K := 1 to Length(L[I]) do
        H := (H xor Ord(L[I][K])) * QWord($100000001B3);
      H := (H xor 10) * QWord($100000001B3);
    end;
    Result := LowerCase(IntToHex(Int64(H), 16));
  finally
    L.Free;
  end;
end;

function HwBootMode(const Root: string): string;
begin
  if DirectoryExists(Root + '/sys/firmware/efi') then
    Result := 'uefi'
  else if DirectoryExists(Root + '/sys/firmware') then
    Result := 'bios'
  else
    Result := 'unknown';
end;

function SchemeString(const S: string): string;
begin
  Result := '"' + StringReplace(StringReplace(S, '\', '\\', [rfReplaceAll]), '"', '\"', [rfReplaceAll]) + '"';
end;

function HwRenderScheme(const BootMode: string; const Modules: THwModList;
  const Fingerprint, DbNote: string): string;
var
  I: LongInt;
  Mods: string;
begin
  Mods := '';
  for I := 0 to High(Modules) do
  begin
    if I > 0 then
      Mods := Mods + ' ';
    Mods := Mods + SchemeString(Modules[I]);
  end;
  Result :=
    ';; SPDX-License-Identifier: LicenseRef-VOLNOSTI' + #10 +
    ';; '#$FA#$C7#$C5#$CE#$C5#$D2#$CF#$D7#$C1#$CE#$CF' '#$DA' '#$DA#$C1#$CC#$A6#$DA#$C1' '#$C3#$A6#$A4#$A7' '#$CD#$C1#$DB#$C9#$CE#$C9' (ADR 0028). '#$EE#$C5' '#$D0#$D2#$C1#$D7#$C9#$D4#$C9' '#$D7#$D2#$D5#$DE#$CE#$D5': '#$D0#$C5#$D2#$C5#$C7#$C5#$CE#$C5#$D2#$D5#$D7#$C1#$D4#$C9'.' + #10 +
    ';; '#$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB': ' + Fingerprint + #10 +
    ';; ' + DbNote + #10 +
    '(define-module (wsm hardware generated)' + #10 +
    '  #:export (hardware-fingerprint hardware-boot-mode hardware-initrd-modules))' + #10 + #10 +
    '(define hardware-fingerprint ' + SchemeString(Fingerprint) + ')' + #10 +
    '(define hardware-boot-mode ' + SchemeString(BootMode) + ')' + #10 +
    ';; '#$ED#$CF#$C4#$D5#$CC#$A6', '#$C2#$C5#$DA' '#$D1#$CB#$C9#$C8' '#$CE#$C5' '#$D0#$A6#$C4#$CE#$A6#$CD#$C1#$A4#$D4#$D8#$D3#$D1' '#$CB#$CF#$D2#$C5#$CE#$C5#$D7#$C1' '#$D3#$C9#$D3#$D4#$C5#$CD#$C1'; '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$D2#$CF#$DA#$CB#$D2#$C9#$D7#$C1#$A4' Guix.' + #10 +
    '(define hardware-initrd-modules' + #10 +
    '  (list ' + Mods + '))' + #10;
end;


function HwBuildScheme(const Root: string; out Text, Err: string): Boolean;
var
  Dir: string;
  M, Mods: THwModList;
begin
  Text := '';
  Err := '';
  if not HwFindModuleDb(Root, Dir) then
  begin
    Err := #$C2#$C1#$DA#$C1' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$D1#$C4#$D2#$C1' (modules.alias) '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$C1' '#$D7' '#$D3#$C9#$D3#$D4#$C5#$CD#$A6', '#$DD#$CF' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$CC#$C1#$D3#$D8'';
    Exit(False);
  end;
  M := HwCollectModaliases(Root);
  if Length(M) = 0 then
  begin
    Err := #$D1#$C4#$D2#$CF' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$C1#$CC#$CF' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0' '#$D7' sys/bus';
    Exit(False);
  end;
  Mods := HwModulesFor(M, ReadWhole(Dir + '/modules.alias'), ReadWhole(Dir + '/modules.builtin'));
  Text := HwRenderScheme(HwBootMode(Root), Mods, HwFingerprint(M), #$C2#$C1#$DA#$C1' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7': ' + Dir);
  Result := True;
end;

end.
