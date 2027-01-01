{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стан системи Guix, лише читання (ADR 0027, крок 1).

  Усе береться зі звичайних файлів і посилань, без виклику `guix` і без звернення до демона:
    <корінь>/run/current-system/parameters     (boot-parameters ...): підпис системи
    <корінь>/run/current-system/profile/manifest   (manifest (version 4) (packages ...)): пакети
    <корінь>/var/guix/profiles/system-N-link   покоління системи, system: поточне
    <корінь>/run/current-system, run/booted-system   поточна й завантажена система
  Корінь це '' у живій системі й тимчасовий каталог у перевірках. Нічого не пишеться й не
  виконується.
}
unit vy_sysinfo;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  SyMaxText = 262144;     { довший файл вважається хибним }
  SyMaxPkgs = 128;        { пакетів у переліку }

type
  TSyPkg = record
    Name: string[39];
    Version: string[23];
  end;

  TSysInfo = record
    Label_: string[63];   { "GNU with Linux-Libre 7.3.5" з parameters }
    Kernel: string[47];   { "Linux-Libre 7.3.5" }
    ArgCount: LongInt;    { аргументів ядра }
    Gen: LongInt;         { номер поточного покоління, -1 якщо невідомо }
    GenCount: LongInt;    { скільки покоління знайдено }
    Booted: LongInt;      { 0 невідомо, 1 та сама система, 2 інша: потрібне перезавантаження }
    PkgTotal: LongInt;    { пакетів у маніфесті }
    PkgCount: LongInt;    { скільки в Pkg (до SyMaxPkgs) }
    Pkg: array[0..SyMaxPkgs - 1] of TSyPkg;
  end;

{ Прибирає рядки, що повністю складаються з коментаря (;...): розбирач S-виразів їх не знає. }
function SysStripComments(const S: string): string;
{ Назва ядра з підпису запису завантажувача: "GNU with Linux 6.18" -> "Linux 6.18". }
function KernelFromLabel(const L: string): string;
{ Розбирає вміст файлу parameters. Повертає '' або опис помилки. }
function SysParseParameters(const Text: string; var Info: TSysInfo): string;
{ Розбирає вміст manifest (підтримуються версії 3 і 4). Повертає '' або опис помилки. }
function SysParseManifest(const Text: string; var Info: TSysInfo): string;
{ Номер із назви "system-12-link"; -1, якщо назва інша. }
function SysGenNumber(const LinkName: string): LongInt;
{ Усе разом із кореня Root. Повертає '' або опис першої помилки (частина полів може бути
  заповнена). }
function SysRead(const Root: string; var Info: TSysInfo): string;

implementation

uses
  vy_os_types, vy_os, vy_sexpr
  {$IFDEF UNIX}{$IFNDEF WSM_KERNEL}, BaseUnix{$ENDIF}{$ENDIF};

function SysStripComments(const S: string): string;
var
  I, Start: LongInt;
  Line: string;
  J: LongInt;
  Skip: Boolean;
begin
  SysStripComments := '';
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
        SysStripComments := SysStripComments + Line + #10;
    end;
end;

function KernelFromLabel(const L: string): string;
const
  Pref = 'GNU with ';
begin
  if Copy(L, 1, Length(Pref)) = Pref then
    KernelFromLabel := Copy(L, Length(Pref) + 1, Length(L))
  else
    KernelFromLabel := L;
end;

function SysParseParameters(const Text: string; var Info: TSysInfo): string;
var
  T: TSxTree;
  Root, P, C, K: LongInt;
begin
  SysParseParameters := SxParse(SysStripComments(Text), T);
  if SysParseParameters <> '' then
    Exit;
  Root := SxChild(T, 0);
  if (Root < 0) or (T.N[Root].Kind <> SxList) or (SxChild(T, Root) < 0) or
     (T.N[SxChild(T, Root)].Text <> 'boot-parameters') then
    Exit('parameters: це не boot-parameters');
  P := SxFindList(T, Root, 'label');
  if P < 0 then
    Exit('parameters: немає підпису системи');
  C := SxNextOf(T, SxChild(T, P));
  if (C < 0) or (T.N[C].Kind <> SxStr) then
    Exit('parameters: підпис не рядок');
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
  SysParseManifest := SxParse(SysStripComments(Text), T);
  if SysParseManifest <> '' then
    Exit;
  Root := SxChild(T, 0);
  if (Root < 0) or (T.N[Root].Kind <> SxList) or (SxChild(T, Root) < 0) or
     (T.N[SxChild(T, Root)].Text <> 'manifest') then
    Exit('manifest: це не manifest');
  V := SxFindList(T, Root, 'version');
  if V < 0 then
    Exit('manifest: немає версії');
  Ver := SxNextOf(T, SxChild(T, V));
  if Ver >= 0 then VerText := T.N[Ver].Text else VerText := '';
  if (VerText <> '3') and (VerText <> '4') then
    Exit('manifest: невідома версія ' + Copy(VerText, 1, 12));
  Pk := SxFindList(T, Root, 'packages');
  if Pk < 0 then
    Exit('manifest: немає packages');
  List := SxNextOf(T, SxChild(T, Pk));
  if (List < 0) or (T.N[List].Kind <> SxList) then
    Exit('manifest: packages не перелік');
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
    Exit('manifest: жодного пакета');
end;

function SysGenNumber(const LinkName: string): LongInt;
const
  Pref = 'system-';
  Suf = '-link';
var
  Mid: string;
  N, I: LongInt;
begin
  SysGenNumber := -1;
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
  SysGenNumber := N;
end;

function ReadText(const Path: string; var Text: string): string;
var
  F: TOsFile;
  N: Int64;
  R: TOsResult;
begin
  Text := '';
  ReadText := '';
  if OsFileExists(Path) <> osOk then
    Exit('немає файла ' + OsExtractFileName(Path));

  { Без try..except: TOsFile не кидає, а повертає код. У ядрі винятків
    немає, і покладатись на них тут означало б зробити модуль
    непридатним саме там, де він потрібен. }
  OsFileInit(F);
  R := OsFileOpen(F, Path);
  if R <> osOk then
    Exit('не вдалося відкрити ' + OsExtractFileName(Path) + ': ' + OsResultText(R));
  N := F.Size;
  if (N <= 0) or (N > SyMaxText) then
  begin
    OsFileClose(F);
    Exit('файл ' + OsExtractFileName(Path) + ' порожній або завеликий');
  end;
  R := OsFileReadAll(F, Text);
  if R <> osOk then
  begin
    Text := '';
    OsFileClose(F);
    Exit('не вдалося прочитати ' + OsExtractFileName(Path) + ': ' + OsResultText(R));
  end;
  OsFileClose(F);
end;

{$IFDEF UNIX}
{$IFNDEF WSM_KERNEL}
function LinkTarget(const Path: string): string;
var
  Buf: array[0..1023] of Char;
  N: LongInt;
begin
  LinkTarget := '';
  N := fpReadLink(PChar(Path), @Buf[0], SizeOf(Buf) - 1);
  if N > 0 then
    SetString(LinkTarget, PChar(@Buf[0]), N);
end;
{$ENDIF}
{$ENDIF}

function SysRead(const Root: string; var Info: TSysInfo): string;
var
  Text, E1, E2: string;
  SR: TOsSearchRec;
  G, Max: LongInt;
  Cur, Boot: string;
begin
  FillChar(Info, SizeOf(Info), 0);
  Info.Gen := -1;
  Info.Booted := 0;
  SysRead := '';
  E1 := ReadText(Root + '/run/current-system/parameters', Text);
  if E1 = '' then
    E1 := SysParseParameters(Text, Info);
  E2 := ReadText(Root + '/run/current-system/profile/manifest', Text);
  if E2 = '' then
    E2 := SysParseManifest(Text, Info);
  { покоління }
  Max := -1;
  { Обхід через шар: кінець переліку - це osNotFound, а не помилка,
    і саме на цьому тримається цикл. }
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
  {$IFDEF WSM_KERNEL}
  { У ядрі не читаємо host symlink-и; невідомий стан чесніший за припущення. }
  Cur := '';
  Boot := '';
  if Max >= 0 then
    Info.Gen := Max;
  Info.Booted := 0;
  {$ELSE}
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
  {$ENDIF}
  if E1 <> '' then
    SysRead := E1
  else if E2 <> '' then
    SysRead := E2;
end;

end.
