{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Від заліза до опису Guix (ADR 0028): які модулі ядра потрібні, щоб система завантажилась на цій
  машині, і текст hardware.scm, який їх називає.

  Джерела лише від самого ядра й Guix, жодних зовнішніх утиліт:
  - /sys/bus/(pci|usb|virtio)/devices/*/modalias: ядро саме каже, як називається пристрій;
  - modules.alias із бази модулів Guix (linux-module-database): які модулі відповідають якому modalias;
  - modules.builtin: що вбудовано в ядро й у initrd не потрібне.
  До initrd беруться лише пристрої, без яких кореневу систему не підняти: накопичувачі (клас 01),
  USB-контролери (0c03), USB-накопичувачі й клавіатури, virtio-блок. Мережу, графіку, звук ядро
  підвантажить саме вже з кореневої системи. Залежності модулів розкриває сам Guix.

  Модуль лише читає файли; нічого не запускає й не пише.
}
unit vy_hw_modules;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

interface

type
  THwModList = array of string;

{ Збіг за зразком, як fnmatch ядра: * ? [набір] [!набір]. }
function HwFnMatch(const Pat, S: string): Boolean;

{ Чи потрібен цей пристрій у initrd. }
function HwInitrdWanted(const Modalias: string): Boolean;

{ Модалиаси пристроїв із <Root>/sys/bus/(pci|usb|virtio)/devices; порядок і повтори як є. }
function HwCollectModaliases(const Root: string): THwModList;

{ Модулі для initrd: усі модулі з AliasText, що відповідають потрібним пристроям, без вбудованих
  (BuiltinText). Впорядковано, без повторів. }
function HwModulesFor(const Modaliases: THwModList; const AliasText, BuiltinText: string): THwModList;

{ Каталог бази модулів (де лежить modules.alias) під Root; '' якщо не знайдено.
  Якщо реліз ядра невідомий, перевіряються підкаталоги, доки не знайдеться база з modules.alias. }
function HwFindModuleDb(const Root: string; out Dir: string): Boolean;

{ Відбиток заліза: FNV-1a 64 від впорядкованих унікальних modalias PCI/USB/virtio (шістнадцятково).
  Однакові моделі дають однаковий відбиток; різна ревізія плати чи диск дають інший. }
function HwFingerprint(const Modaliases: THwModList): string;

{ uefi, якщо ядро показало /sys/firmware/efi; інакше bios; якщо немає й /sys/firmware, то unknown. }
function HwBootMode(const Root: string): string;

{ Уся дорога: sys + база модулів -> текст hardware.scm. Err не порожній, якщо бази модулів немає
  (тоді текст не повертається: список без бази був би вгаданий). }
function HwBuildScheme(const Root: string; out Text, Err: string): Boolean;

{ Текст hardware.scm: модуль Guile з даними, який operating-system може підключити. }
function HwRenderScheme(const BootMode: string; const Modules: THwModList;
  const Fingerprint, DbNote: string): string;

implementation

uses
  SysUtils, Classes;

function HwFnMatch(const Pat, S: string): Boolean;
var
  P, I, StarP, StarI: LongInt;

  { Збіг одного символа з набором, що починається на Pat[P] = '['; повертає позицію після ']'. }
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

{ Значення після ключа в modalias, два символи: pci:...bc01sc06, usb:...ic08isc06. }
function TwoAfter(const S, Key: string): string;
var
  P, I: LongInt;
begin
  Result := '';
  if (Key = '') or (Length(S) < Length(Key)) then
    Exit;
  P := 0;
  { Hex-ID виробника/пристрою теж може містити "bc"; потрібен маркер із хвоста. }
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
    { інтерфейс: ic08 накопичувач, ic03 HID (клавіатура для пароля диска) }
    Base := UpperCase(TwoAfter(Modalias, 'ic'));
    Result := (Base = '08') or (Base = '03');
  end
  else if Copy(Modalias, 1, 7) = 'virtio:' then
    { d00000002 блок, d00000009 9p }
    Result := (Pos('d00000002v', Modalias) = 8) or (Pos('d00000009v', Modalias) = 8);
end;

{ Читає блоками: у sysfs і procfs розмір файла в метаданих не відповідає вмісту (звичайно 4096). }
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
      { лише псевдоніми шин, що нас цікавлять }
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
    ';; Згенеровано з заліза цієї машини (ADR 0028). Не правити вручну: перегенерувати.' + #10 +
    ';; Відбиток: ' + Fingerprint + #10 +
    ';; ' + DbNote + #10 +
    '(define-module (wsm hardware generated)' + #10 +
    '  #:export (hardware-fingerprint hardware-boot-mode hardware-initrd-modules))' + #10 + #10 +
    '(define hardware-fingerprint ' + SchemeString(Fingerprint) + ')' + #10 +
    '(define hardware-boot-mode ' + SchemeString(BootMode) + ')' + #10 +
    ';; Модулі, без яких не піднімається коренева система; залежності розкриває Guix.' + #10 +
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
    Err := 'база модулів ядра (modules.alias) не знайдена в системі, що завантажилась';
    Exit(False);
  end;
  M := HwCollectModaliases(Root);
  if Length(M) = 0 then
  begin
    Err := 'ядро не показало жодного пристрою в sys/bus';
    Exit(False);
  end;
  Mods := HwModulesFor(M, ReadWhole(Dir + '/modules.alias'), ReadWhole(Dir + '/modules.builtin'));
  Text := HwRenderScheme(HwBootMode(Root), Mods, HwFingerprint(M), 'база модулів: ' + Dir);
  Result := True;
end;

end.
