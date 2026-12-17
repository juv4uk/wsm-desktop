{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Джерело пакетів установки (#1651): реальні NAR, narinfo, index.txt і манифест у тимчасовій теці.
  Перевіряє, що підмінений байт, відсутній пакет, чужий хеш і подібне зупиняють усе до запису, а
  збій посеред розгортання відкочується до порожнього сховища. Нічого поза TMP не чіпає. }
program bazar_source_selftest;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}BaseUnix, {$ENDIF}SysUtils, Classes, bazar_manifest, bazar_manager, bazar_nar, bazar_sha256, bazar_narinfo,
  bazar_narinfo_render, bazar_source;

var
  Total, Failed: LongInt;
  Work: string;
  Counter: LongInt = 0;
  CardIdOverride: string = '';   { якщо не порожній, id у картці відрізняється від імені пакета }
  DepName: string = 'alpha';     { ім'я залежності }
  TopName: string = 'beta';      { ім'я залежного }

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Total);
  if Condition then
    WriteLn('ok    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

procedure WriteText(const Path, Text: string);
var
  F: TFileStream;
begin
  ForceDirectories(ExtractFileDir(Path));
  F := TFileStream.Create(Path, fmCreate);
  try
    if Text <> '' then
      F.WriteBuffer(Text[1], Length(Text));
  finally
    F.Free;
  end;
end;

function ReadText(const Path: string): string;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

procedure Replace(const Path, Old, New: string);
var
  T: string;
  P: SizeInt;
begin
  T := ReadText(Path);
  P := Pos(Old, T);
  if P = 0 then
    raise Exception.Create('у ' + Path + ' нема «' + Old + '»');
  WriteText(Path, Copy(T, 1, P - 1) + New + Copy(T, P + Length(Old), Length(T)));
end;

function IconText: string;
var
  I: LongInt;
begin
  Result := '';
  for I := 1 to 32 do
    Result := Result + StringOfChar('.', 32) + #10;
end;

function CardIdOr(const Name: string): string;
begin
  if CardIdOverride <> '' then
    Result := CardIdOverride
  else
    Result := Name;
end;

type
  TFix = record
    Src: string;        { тека джерела }
    IdA, IdB: string;
    InfoA, InfoB: string;
    Manifest: TBazarManifest;
  end;

{ Один пакет: тека з карткою, NAR, narinfo; повертає ID і ім'я narinfo. }
procedure MakePackage(const Src, Name: string; const CardTail: string;
  const Refs: array of string; WithCard: Boolean; out Id, InfoName: string);
var
  Pkg, Tmp, NarTmp, Hex: string;
  F: TFileStream;
  Size: QWord;
  Info: string;
begin
  Inc(Counter);
  Pkg := Work + PathDelim + 'pkg' + IntToStr(Counter);
  ForceDirectories(Pkg);
  if WithCard then
    WriteText(Pkg + PathDelim + 'package.card',
      'card=2' + #10 + 'id=' + CardIdOr(Name) + #10 + 'version=1.0' + #10 + 'title=Тест ' + Name + #10 +
      'licence=LicenseRef-VOLNOSTI' + #10 + 'system=0.1' + #10 + 'icon=icon.txt' + #10 + CardTail)
  else
    WriteText(Pkg + PathDelim + 'readme.txt', 'без картки');
  WriteText(Pkg + PathDelim + 'icon.txt', IconText);
  Tmp := Work + PathDelim + 'nar' + IntToStr(Counter) + '.nar';
  PackNarSafely(Pkg, Tmp);
  F := TFileStream.Create(Tmp, fmOpenRead or fmShareDenyWrite);
  try
    Size := QWord(F.Size);
    Hex := Sha256Stream(F);
  finally
    F.Free;
  end;
  Id := Name + '-1.0-' + Copy(Hex, 1, 7);
  NarTmp := Src + PathDelim + 'nar' + PathDelim + Id + '.nar';
  ForceDirectories(ExtractFileDir(NarTmp));
  if not RenameFile(Tmp, NarTmp) then
    raise Exception.Create('не вдалося покласти NAR');
  Info := NarInfoRender('/bazar/' + Id, 'nar/' + Id + '.nar', 'none', Hex, Hex, Size, Size, Refs);
  if Info = '' then
    raise Exception.Create('NarInfoRender відмовив для ' + Id);
  InfoName := Copy(NarInfoHashNixBase32(Hex), 1, 32) + '.narinfo';
  WriteText(Src + PathDelim + InfoName, Info);
end;

{ Два пакети: A без залежностей і B, що потребує A. BExtra додається до картки B. }
function Build(const BExtra: string; BRefsExtra: Boolean): TFix;
var
  Index, Err: string;
  Sel: array of string;
begin
  Inc(Counter);
  Result.Src := Work + PathDelim + 'src' + IntToStr(Counter);
  ForceDirectories(Result.Src);
  MakePackage(Result.Src, DepName, '', [], True, Result.IdA, Result.InfoA);
  if BRefsExtra then
    MakePackage(Result.Src, TopName, 'needs.1=' + Result.IdA + #10 + BExtra,
      ['00000000000000000000000000000000-ghost-9.9'], True, Result.IdB, Result.InfoB)
  else
    MakePackage(Result.Src, TopName, 'needs.1=' + Result.IdA + #10 + BExtra,
      [], True, Result.IdB, Result.InfoB);
  Index := Result.IdA + ' ' + Result.InfoA + #10 + Result.IdB + ' ' + Result.InfoB + #10;
  WriteText(Result.Src + PathDelim + 'index.txt', Index);
  SetLength(Sel, 2);
  Sel[0] := Result.IdA;
  Sel[1] := Result.IdB;
  if not BazarManifestFromIndex(Index, 1, 'none', Sel, Result.Manifest, Err) then
    raise Exception.Create('манифест: ' + Err);
end;

function NewRoot: string;
begin
  Inc(Counter);
  Result := Work + PathDelim + 'root' + IntToStr(Counter);
end;

function StoreCount(const Root: string): LongInt;
var
  Items: TBazarInstalledPackages;
  Trunc: Boolean;
  Err: string;
begin
  Result := -1;
  if DirectoryExists(Root) and BazarManagerList(Root, Items, Trunc, Err) then
    Result := Length(Items);
end;

procedure SetLine(const Path, Key, Value: string);
var
  T: string;
  P, E: SizeInt;
begin
  T := ReadText(Path);
  P := Pos(Key + ': ', T);
  if P = 0 then
    raise Exception.Create('нема поля ' + Key);
  E := P;
  while (E <= Length(T)) and (T[E] <> #10) do
    Inc(E);
  WriteText(Path, Copy(T, 1, P - 1) + Key + ': ' + Value + Copy(T, E, Length(T)));
end;

procedure FlipByte(const Path: string);
var
  F: TFileStream;
  B: Byte;
begin
  F := TFileStream.Create(Path, fmOpenReadWrite);
  try
    F.Position := F.Size div 2;
    F.ReadBuffer(B, 1);
    B := B xor $01;
    F.Position := F.Size div 2;
    F.WriteBuffer(B, 1);
  finally
    F.Free;
  end;
end;

var
  Fix, Fix2, Fix3: TFix;
  Src: TBazarSource;
  Src2: TBazarSource;
  Err, Root, Id1, Id2, Info1: string;
  Installed: LongInt;
  M: TBazarManifest;
  Sel: array of string;
  I: LongInt;
begin
  Total := 0;
  Failed := 0;
  Work := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'bazar-source-selftest-' +
    IntToStr(GetTickCount64);
  ForceDirectories(Work);
  try
    { --- нормальний шлях --- }
    Fix := Build('', False);
    Check('перевірка джерела проходить', BazarSourceVerify(Fix.Src, Fix.Manifest, 1, Src, Err));
    Check('залежність іде перед залежним',
      (Src.Count = 2) and (Src.Packages[0].Id = Fix.IdA) and (Src.Packages[1].Id = Fix.IdB));
    Check('SHA-256 NAR записано', (Length(Src.Packages[0].NarSha256) = 64) and
      (Src.Packages[0].NarSize > 0));
    Check('порядок детермінований',
      BazarSourceVerify(Fix.Src, Fix.Manifest, 1, Src2, Err) and (Src2.Count = 2) and
      (Src2.Packages[0].Id = Src.Packages[0].Id) and (Src2.Packages[1].Id = Src.Packages[1].Id));
    Check('Verify нічого не створює поза джерелом', not DirectoryExists(Work + PathDelim + 'rootx'));

    Root := NewRoot;
    Check('розгортання в нове сховище', BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err));
    Check('встановлено обидва пакети', (Installed = 2) and (StoreCount(Root) = 2));
    Check('ID встановлених збігаються з манифестом',
      DirectoryExists(Root + PathDelim + Fix.IdA) and DirectoryExists(Root + PathDelim + Fix.IdB));
    Check('повторне розгортання в непорожнє сховище відмовляє',
      (not BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err)) and (Installed = 0) and
      (StoreCount(Root) = 2) and (Pos('не порожнє', Err) > 0));

    { --- підміна й відсутність: Verify зупиняє, сховища не існує --- }
    Fix2 := Build('', False);
    FlipByte(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar');
    Check('підмінений байт у NAR зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Src.Count = 0));

    Fix2 := Build('', False);
    DeleteFile(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdB + '.nar');
    Check('відсутній NAR зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos(Fix2.IdB, Err) > 0));

    Fix2 := Build('', False);
    DeleteFile(Fix2.Src + PathDelim + Fix2.InfoA);
    Check('відсутній narinfo зупиняє перевірку',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    Fix2 := Build('', False);
    DeleteFile(Fix2.Src + PathDelim + 'index.txt');
    Check('відсутній index.txt зупиняє перевірку',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    Fix2 := Build('', False);
    WriteText(Fix2.Src + PathDelim + 'index.txt', Fix2.IdA + ' ' + Fix2.InfoA + #10);
    Check('пакет манифеста поза index.txt зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('index.txt', Err) > 0));

    Fix2 := Build('', False);
    WriteText(Fix2.Src + PathDelim + 'index.txt', Fix2.IdA + ' ' + Fix2.InfoA + #10 +
      Fix2.IdA + ' ' + Fix2.InfoA + #10 + Fix2.IdB + ' ' + Fix2.InfoB + #10);
    Check('повтор id в index.txt неоднозначний',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('кілька разів', Err) > 0));

    Fix2 := Build('', False);
    WriteText(Fix2.Src + PathDelim + 'index.txt', Fix2.IdA + ' ' + Fix2.InfoB + #10 +
      Fix2.IdB + ' ' + Fix2.InfoB + #10);
    Check('index.txt з чужим narinfo відхиляється',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    { --- поля narinfo --- }
    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'Compression: none', 'Compression: xz');
    Check('xz відхиляється з окремою причиною',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('xz', Err) > 0));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'Compression: none', 'Compression: zstd');
    Check('інше стиснення відхиляється', not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'URL: nar/' + Fix2.IdA + '.nar', 'URL: nar/../' + Fix2.IdA + '.nar');
    Check('обхід каталогів в URL відхиляється',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('URL', Err) > 0));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'StorePath: /bazar/' + Fix2.IdA, 'StorePath: /bazar/' + Fix2.IdB);
    Check('StorePath не за ID відхиляється', not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'NarSize: ', 'NarSize: 1');
    Check('NarSize, що не збігається, відхиляється',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'FileSize: ', 'FileSize: 1');
    Check('FileSize, що не збігається при none, відхиляється',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'URL: nar/' + Fix2.IdA + '.nar' + #10, 'URL: nar/' + Fix2.IdA +
      '.nar' + #10 + 'URL: nar/' + Fix2.IdA + '.nar' + #10);
    Check('повтор поля narinfo відхиляється', not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'NarSize: ', 'Zzz: x' + #10 + 'NarSize: ');
    Check('зайве поле narinfo не заважає, а хеші все одно звіряються',
      BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    { повтор поля в кінці narinfo, коли всі обов'язкові поля вже є }
    Fix2 := Build('', False);
    WriteText(Fix2.Src + PathDelim + Fix2.InfoA, ReadText(Fix2.Src + PathDelim + Fix2.InfoA) +
      'URL: nar/' + Fix2.IdA + '.nar' + #10);
    Check('повтор поля після повного набору відхиляється',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));

    { narinfo під іменем, що не відповідає хешу NAR (index і манифест узгоджені) }
    Fix2 := Build('', False);
    Id1 := StringOfChar('a', 32) + '.narinfo';
    Check('підготовка: narinfo перейменовано',
      RenameFile(Fix2.Src + PathDelim + Fix2.InfoA, Fix2.Src + PathDelim + Id1));
    Replace(Fix2.Src + PathDelim + 'index.txt', Fix2.InfoA, Id1);
    Check('манифест для перейменованого narinfo збирається',
      BazarManifestFromIndex(ReadText(Fix2.Src + PathDelim + 'index.txt'), 1, 'none',
        [Fix2.IdA, Fix2.IdB], M, Err));
    Check('ім''я narinfo не за хешем NAR зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, M, 1, Src, Err)) and (Pos('ім''я narinfo', Err) > 0));

    { NarHash і FileHash підмінені узгоджено: перевірка проти реального NAR мусить зупинити }
    Fix2 := Build('', False);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'NarHash', 'sha256:' + NarInfoHashNixBase32(StringOfChar('a', 64)));
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'FileHash', 'sha256:' + NarInfoHashNixBase32(StringOfChar('a', 64)));
    Check('підмінений NarHash і FileHash у narinfo зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('narinfo', Err) > 0));

    Fix2 := Build('', False);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'NarSize', '99999');
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'FileSize', '99999');
    Check('узгоджено підмінений розмір у narinfo зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('narinfo', Err) > 0));

    { --- ID прив'язаний до вмісту --- }
    Fix2 := Build('', False);
    I := 0;
    Id1 := Fix2.IdA;
    Id2 := Copy(Id1, 1, Length(Id1) - 7) + '0000000';
    Info1 := Fix2.InfoA;
    Check('чужий 7hex у ID відхиляється',
      (Id1 <> Id2) and (RenameFile(Fix2.Src + PathDelim + 'nar' + PathDelim + Id1 + '.nar',
        Fix2.Src + PathDelim + 'nar' + PathDelim + Id2 + '.nar')));
    Replace(Fix2.Src + PathDelim + Info1, 'StorePath: /bazar/' + Id1, 'StorePath: /bazar/' + Id2);
    Replace(Fix2.Src + PathDelim + Info1, 'URL: nar/' + Id1 + '.nar', 'URL: nar/' + Id2 + '.nar');
    Replace(Fix2.Src + PathDelim + 'index.txt', Id1, Id2);
    M := Fix2.Manifest;
    for I := 0 to M.PackageCount - 1 do
      if M.Packages[I].Id = Id1 then
        M.Packages[I].Id := Id2;
    Check('ID з іншим хешем, ніж NAR, зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, M, 1, Src, Err)) and (Pos('7 hex', Err) > 0));

    { --- залежності й апаратний клас --- }
    Fix2 := Build('', True);
    Check('посилання narinfo поза манифестом зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('ghost', Err) > 0));

    Fix2 := Build('needs.2=other-1.0-abcdef1' + #10, False);
    Check('залежність картки поза манифестом зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('other-1.0', Err) > 0));

    Fix2 := Build('hw=v3' + #10, False);
    Check('пакет вищого апаратного класу відхиляється',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('потребує', Err) > 0));
    Check('той самий пакет приймається на машині v3', BazarSourceVerify(Fix2.Src, Fix2.Manifest, 3, Src, Err));
    Check('клас машини поза 1..4 відхиляється',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 0, Src, Err)) and
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 5, Src, Err)));

    { id у картці не збігається з іменем пакета в ID }
    CardIdOverride := 'other';
    Fix2 := Build('', False);
    CardIdOverride := '';
    Check('id у картці не за ID пакета зупиняє перевірку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)) and (Pos('id-version', Err) > 0));

    { залежність, що за іменем іде після залежного, все одно ставиться першою }
    DepName := 'zulu';
    TopName := 'alpha';
    Fix2 := Build('', False);
    DepName := 'alpha';
    TopName := 'beta';
    Check('манифест сортує залежного перед залежністю', Fix2.Manifest.Packages[0].Id = Fix2.IdB);
    Check('залежність ставиться першою попри порядок манифеста',
      BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err) and (Src.Count = 2) and
      (Src.Packages[0].Id = Fix2.IdA) and (Src.Packages[1].Id = Fix2.IdB));
    Root := NewRoot;
    Check('і розгортається в цьому порядку',
      BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err) and (StoreCount(Root) = 2));

    { --- пакет без картки --- }
    Fix3.Src := Work + PathDelim + 'nocard';
    MakePackage(Fix3.Src, 'plain', '', [], False, Fix3.IdA, Fix3.InfoA);
    WriteText(Fix3.Src + PathDelim + 'index.txt', Fix3.IdA + ' ' + Fix3.InfoA + #10);
    SetLength(Sel, 1);
    Sel[0] := Fix3.IdA;
    Check('манифест для пакета без картки збирається',
      BazarManifestFromIndex(Fix3.IdA + ' ' + Fix3.InfoA + #10, 1, 'none', Sel, Fix3.Manifest, Err));
    Check('пакет без package.card не розгортається з джерела',
      (not BazarSourceVerify(Fix3.Src, Fix3.Manifest, 1, Src, Err)) and (Pos('package.card', Err) > 0));

    { --- порожній і пошкоджений ввід --- }
    FillChar(M, SizeOf(M), 0);
    Check('манифест без пакетів відхиляється', not BazarSourceVerify(Fix.Src, M, 1, Src, Err));
    Check('порожня тека джерела відхиляється', not BazarSourceVerify('', Fix.Manifest, 1, Src, Err));
    Check('нема теки джерела', not BazarSourceVerify(Work + PathDelim + 'nope', Fix.Manifest, 1, Src, Err));

    {$IFDEF UNIX}
    Fix2 := Build('', False);
    Id1 := Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar';
    RenameFile(Id1, Fix2.Src + PathDelim + 'real.nar');
    Check('символічне посилання замість NAR відхиляється',
      (FpSymlink(PChar(Fix2.Src + PathDelim + 'real.nar'), PChar(Id1)) = 0) and
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err)));
    {$ENDIF}

    { --- межі розгортання --- }
    Root := NewRoot;
    FillChar(Src, SizeOf(Src), 0);
    Check('порожнє Source відмовляє й нічого не створює',
      (not BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err)) and (not DirectoryExists(Root)));

    BazarSourceVerify(Fix.Src, Fix.Manifest, 1, Src, Err);
    Check('підпис без теки ключів відмовляє до першого запису',
      (not BazarSourceDeploy(Src, Root, '', True, 1, Installed, Err)) and (not DirectoryExists(Root)) and
      (Pos('довірених', Err) > 0));
    Check('сховище в теці джерела відмовляє до запису',
      (not BazarSourceDeploy(Src, Fix.Src + PathDelim + 'store', '', False, 1, Installed, Err)) and
      (not DirectoryExists(Fix.Src + PathDelim + 'store')));
    Check('клас машини для розгортання перевіряється',
      (not BazarSourceDeploy(Src, Root, '', False, 9, Installed, Err)) and (not DirectoryExists(Root)));

    Root := NewRoot;
    ForceDirectories(Root + PathDelim + 'demo-1.0-0123456');
    Check('непорожнє сховище не змінюється',
      (not BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err)) and (StoreCount(Root) = 1) and
      (not DirectoryExists(Root + PathDelim + Fix.IdA)));

    { --- збій посеред розгортання: відкат до порожнього сховища --- }
    Fix2 := Build('', False);
    Check('перевірка до підміни проходить', BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err));
    Id1 := Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdB + '.nar';
    FlipByte(Id1);
    Root := NewRoot;
    Check('підміна після перевірки зупиняє розгортання',
      (not BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err)) and (Installed = 0));
    Check('відкат залишає сховище порожнім', StoreCount(Root) = 0);
    Check('текст помилки називає пакет і відкат', (Pos(Fix2.IdB, Err) > 0) and (Pos('відкат', Err) > 0));

    { --- після відкату те саме джерело з цілим NAR розгортається в це ж сховище --- }
    Fix2 := Build('', False);
    BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Src, Err);
    Check('після відкату сховище придатне до нового розгортання',
      BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err) and (Installed = 2) and
      (StoreCount(Root) = 2));
  finally
    RemoveTree(Work);
  end;
  WriteLn('перевірок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_SOURCE_SELFTEST_OK');
end.
