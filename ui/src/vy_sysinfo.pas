{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стан системи Guix, лише читання (ADR 0027, крок 1).

  Усе береться з╕ звичайних файл╕в ╕ посилань, без виклику `guix` ╕ без звернення до демона:
    <кор╕нь>/run/current-system/parameters     (boot-parameters ...): п╕дпис системи
    <кор╕нь>/run/current-system/profile/manifest   (manifest (version 4) (packages ...)): пакети
    <кор╕нь>/var/guix/profiles/system-N-link   покол╕ння системи, system: поточне
    <кор╕нь>/run/current-system, run/booted-system   поточна й завантажена система
  Кор╕нь це '' у жив╕й систем╕ й тимчасовий каталог у перев╕рках. Н╕чого не пишеться й не
  викону╓ться.
}
unit vy_sysinfo;

{$mode objfpc}{$H+}

interface

uses
  vy_shepherd;

const
  SyMaxText = 262144;     { довший файл вважа╓ться хибним }
  SyMaxPkgs = 128;        { пакет╕в у перел╕ку }

type
  TSyPkg = record
    Name: string[39];
    Version: string[23];
  end;

  TSysInfo = record
    Label_: string[63];   { "GNU with Linux-Libre 7.3.5" з parameters }
    Kernel: string[47];   { "Linux-Libre 7.3.5" }
    ArgCount: LongInt;    { аргумент╕в ядра }
    Gen: LongInt;         { номер поточного покол╕ння, -1 якщо нев╕домо }
    GenCount: LongInt;    { ск╕льки покол╕ння знайдено }
    Booted: LongInt;      { 0 нев╕домо, 1 та сама система, 2 ╕нша: потр╕бне перезавантаження }
    PkgTotal: LongInt;    { пакет╕в у ман╕фест╕ }
    PkgCount: LongInt;    { ск╕льки в Pkg (до SyMaxPkgs) }
    Pkg: array[0..SyMaxPkgs - 1] of TSyPkg;
  end;

{ Прибира╓ рядки, що повн╕стю складаються з коментаря (;...): розбирач S-вираз╕в ╖х не зна╓. }
function SysStripComments(const S: string): string;
{ Назва ядра з п╕дпису запису завантажувача: "GNU with Linux 6.18" -> "Linux 6.18". }
function KernelFromLabel(const L: string): string;
{ Розбира╓ вм╕ст файлу parameters. Поверта╓ '' або опис помилки. }
function SysParseParameters(const Text: string; var Info: TSysInfo): string;
{ Розбира╓ вм╕ст manifest (п╕дтримуються верс╕╖ 3 ╕ 4). Поверта╓ '' або опис помилки. }
function SysParseManifest(const Text: string; var Info: TSysInfo): string;
{ Номер ╕з назви "system-12-link"; -1, якщо назва ╕нша. }
function SysGenNumber(const LinkName: string): LongInt;
{ Усе разом ╕з кореня Root. Поверта╓ '' або опис першо╖ помилки (частина пол╕в може бути
  заповнена). }
function SysRead(const Root: string; out Info: TSysInfo): string;

implementation

uses
  vy_os_types, vy_os
  {$IFDEF UNIX}, BaseUnix{$ENDIF};

function SysStripComments(const S: string): string;
var
  I, Start: LongInt;
  Line: string;
  J: LongInt;
  Skip: Boolean;
begin
  Result := '';
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = #10) then
    begin
      Line := Copy(S, Start, I - Start);
      Start := I + 1;
      J := 1;
      while (J <= Length(Line)) and (Line[J] in [' ', #9, #13]) do
        Inc(J);
      Skip := (J <= Length(Line)) and (Line[J] = ';');
      if not Skip and ((I <= Length(S)) or (Line <> '')) then
        Result := Result + Line + #10;
    end;
end;

function KernelFromLabel(const L: string): string;
const
  Pref = 'GNU with ';
begin
  if Copy(L, 1, Length(Pref)) = Pref then
    Result := Copy(L, Length(Pref) + 1, Length(L))
  else
    Result := L;
end;

function SysParseParameters(const Text: string; var Info: TSysInfo): string;
var
  T: TSxTree;
  Root, P, C, K: LongInt;
begin
  Result := SxParse(SysStripComments(Text), T);
  if Result <> '' then
    Exit;
  Root := SxChild(T, 0);
  if (Root < 0) or (T.N[Root].Kind <> SxList) or (SxChild(T, Root) < 0) or
     (T.N[SxChild(T, Root)].Text <> 'boot-parameters') then
    Exit('parameters: '#$C3#$C5' '#$CE#$C5' boot-parameters');
  P := SxFindList(T, Root, 'label');
  if P < 0 then
    Exit('parameters: '#$CE#$C5#$CD#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3#$D5' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9'');
  C := SxNextOf(T, SxChild(T, P));
  if (C < 0) or (T.N[C].Kind <> SxStr) then
    Exit('parameters: '#$D0#$A6#$C4#$D0#$C9#$D3' '#$CE#$C5' '#$D2#$D1#$C4#$CF#$CB'');
  Info.Label_ := Copy(T.N[C].Text, 1, 63);
  Info.Kernel := Copy(KernelFromLabel(T.N[C].Text), 1, 47);
  Info.ArgCount := 0;
  P := SxFindList(T, Root, 'kernel-arguments');
  if P >= 0 then
  begin
    C := SxNextOf(T, SxChild(T, P));
    if (C >= 0) and (T.N[C].Kind = SxList) then
    begin
      K := SxChild(T, C);
      while K >= 0 do
      begin
        Inc(Info.ArgCount);
        K := SxNextOf(T, K);
      end;
    end;
  end;
end;

function SysParseManifest(const Text: string; var Info: TSysInfo): string;
var
  T: TSxTree;
  Root, V, Ver, Pk, List, Item, A: LongInt;
  VerText: string;
begin
  Info.PkgTotal := 0;
  Info.PkgCount := 0;
  Result := SxParse(SysStripComments(Text), T);
  if Result <> '' then
    Exit;
  Root := SxChild(T, 0);
  if (Root < 0) or (T.N[Root].Kind <> SxList) or (SxChild(T, Root) < 0) or
     (T.N[SxChild(T, Root)].Text <> 'manifest') then
    Exit('manifest: '#$C3#$C5' '#$CE#$C5' manifest');
  V := SxFindList(T, Root, 'version');
  if V < 0 then
    Exit('manifest: '#$CE#$C5#$CD#$C1#$A4' '#$D7#$C5#$D2#$D3#$A6#$A7'');
  Ver := SxNextOf(T, SxChild(T, V));
  if Ver >= 0 then VerText := T.N[Ver].Text else VerText := '';
  if (VerText <> '3') and (VerText <> '4') then
    Exit('manifest: '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D7#$C5#$D2#$D3#$A6#$D1' ' + Copy(VerText, 1, 12));
  Pk := SxFindList(T, Root, 'packages');
  if Pk < 0 then
    Exit('manifest: '#$CE#$C5#$CD#$C1#$A4' packages');
  List := SxNextOf(T, SxChild(T, Pk));
  if (List < 0) or (T.N[List].Kind <> SxList) then
    Exit('manifest: packages '#$CE#$C5' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB'');
  Item := SxChild(T, List);
  while Item >= 0 do
  begin
    if T.N[Item].Kind = SxList then
    begin
      A := SxChild(T, Item);
      if (A >= 0) and (T.N[A].Kind = SxStr) then
      begin
        Inc(Info.PkgTotal);
        if Info.PkgCount < SyMaxPkgs then
        begin
          Info.Pkg[Info.PkgCount].Name := Copy(T.N[A].Text, 1, 39);
          A := SxNextOf(T, A);
          if (A >= 0) and (T.N[A].Kind = SxStr) then
            Info.Pkg[Info.PkgCount].Version := Copy(T.N[A].Text, 1, 23)
          else
            Info.Pkg[Info.PkgCount].Version := '';
          Inc(Info.PkgCount);
        end;
      end;
    end;
    Item := SxNextOf(T, Item);
  end;
  if Info.PkgTotal = 0 then
    Exit('manifest: '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$D0#$C1#$CB#$C5#$D4#$C1'');
end;

function SysGenNumber(const LinkName: string): LongInt;
const
  Pref = 'system-';
  Suf = '-link';
var
  Mid: string;
  N, I: LongInt;
begin
  Result := -1;
  if (Length(LinkName) <= Length(Pref) + Length(Suf)) or
     (Copy(LinkName, 1, Length(Pref)) <> Pref) or
     (Copy(LinkName, Length(LinkName) - Length(Suf) + 1, Length(Suf)) <> Suf) then
    Exit;
  Mid := Copy(LinkName, Length(Pref) + 1, Length(LinkName) - Length(Pref) - Length(Suf));
  if Length(Mid) > 9 then
    Exit;
  N := 0;
  for I := 1 to Length(Mid) do
  begin
    if not (Mid[I] in ['0'..'9']) then
      Exit;
    N := N * 10 + Ord(Mid[I]) - Ord('0');
  end;
  Result := N;
end;

function ReadText(const Path: string; out Text: string): string;
var
  F: TOsFile;
  N: Int64;
  R: TOsResult;
begin
  Text := '';
  Result := '';
  if OsFileExists(Path) <> osOk then
    Exit(#$CE#$C5#$CD#$C1#$A4' '#$C6#$C1#$CA#$CC#$C1' ' + OsExtractFileName(Path));

  { Без try..except: TOsFile не кида╓, а поверта╓ код. У ядр╕ винятк╕в
    нема╓, ╕ покладатись на них тут означало б зробити модуль
    непридатним саме там, де в╕н потр╕бен. }
  
  try
    OsFileInit(F);
    R := OsFileOpen(F, Path);
    if R <> osOk then
      Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' ' + OsExtractFileName(Path) + ': ' + OsResultText(R));
    N := F.Size;
    if (N <= 0) or (N > SyMaxText) then
      Exit(#$C6#$C1#$CA#$CC' ' + OsExtractFileName(Path) + ' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C1#$C2#$CF' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA'');
    R := OsFileReadAll(F, Text);
    if R <> osOk then
    begin
      Text := '';
      Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' ' + OsExtractFileName(Path) + ': ' + OsResultText(R));
    end;
  finally
    
  end;
end;

{$IFDEF UNIX}
function LinkTarget(const Path: string): string;
var
  Buf: array[0..1023] of Char;
  N: LongInt;
begin
  Result := '';
  N := fpReadLink(PChar(Path), @Buf[0], SizeOf(Buf) - 1);
  if N > 0 then
    SetString(Result, PChar(@Buf[0]), N);
end;
{$ENDIF}

function SysRead(const Root: string; out Info: TSysInfo): string;
var
  Text, E1, E2: string;
  SR: TOsSearchRec;
  G, Max: LongInt;
  Cur, Boot: string;
begin
  FillChar(Info, SizeOf(Info), 0);
  Info.Gen := -1;
  Info.Booted := 0;
  Result := '';
  E1 := ReadText(Root + '/run/current-system/parameters', Text);
  if E1 = '' then
    E1 := SysParseParameters(Text, Info);
  E2 := ReadText(Root + '/run/current-system/profile/manifest', Text);
  if E2 = '' then
    E2 := SysParseManifest(Text, Info);
  { покол╕ння }
  Max := -1;
  { Обх╕д через шар: к╕нець перел╕ку - це osNotFound, а не помилка,
    ╕ саме на цьому трима╓ться цикл. }
  if OsFindFirst(Root + '/var/guix/profiles/system-*-link', OS_FA_ANY, SR) = osOk then
  begin
    repeat
      G := SysGenNumber(SR.Name);
      if G >= 0 then
      begin
        Inc(Info.GenCount);
        if G > Max then
          Max := G;
      end;
    until OsFindNext(SR) <> osOk;
    OsFindClose(SR);
  end;
  {$IFDEF UNIX}
  G := SysGenNumber(LinkTarget(Root + '/var/guix/profiles/system'));
  if G >= 0 then
    Info.Gen := G
  else if Max >= 0 then
    Info.Gen := Max;
  Cur := LinkTarget(Root + '/run/current-system');
  Boot := LinkTarget(Root + '/run/booted-system');
  if (Cur <> '') and (Boot <> '') then
    if Cur = Boot then Info.Booted := 1 else Info.Booted := 2;
  {$ELSE}
  Cur := '';
  Boot := '';
  if Max >= 0 then
    Info.Gen := Max;
  {$ENDIF}
  if E1 <> '' then
    Result := E1
  else if E2 <> '' then
    Result := E2;
end;

end.
