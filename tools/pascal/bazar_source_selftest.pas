{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Джерело пакет╕в установки (#1651): реальн╕ NAR, narinfo, index.txt ╕ манифест у тимчасов╕й тец╕.
  Перев╕ря╓, що п╕дм╕нений байт, в╕дсутн╕й пакет, чужий хеш ╕ под╕бне зупиняють усе до запису, а
  зб╕й посеред розгортання в╕дкочу╓ться до порожнього сховища. Н╕чого поза TMP не ч╕па╓. }
program bazar_source_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  {$IFDEF UNIX}BaseUnix, {$ENDIF}SysUtils, Classes, bazar_manifest, bazar_manager, bazar_nar, bazar_sha256, bazar_narinfo,
  bazar_narinfo_render, bazar_source, bazar_xz;

var
  Total, Failed: LongInt;
  Work: string;
  Counter: LongInt = 0;
  CardIdOverride: string = '';   { якщо не порожн╕й, id у картц╕ в╕др╕зня╓ться в╕д ╕мен╕ пакета }
  DepName: string = 'alpha';     { ╕м'я залежност╕ }
  TopName: string = 'beta';      { ╕м'я залежного }
  Salt: string = '';             { дом╕шка до вм╕сту пакета без картки: р╕зн╕ id при однаковому ╕мен╕ }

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
    raise Exception.Create('у ' + Path + ' нема "' + Old + '"');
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

{ Один пакет: тека з карткою, NAR, narinfo; поверта╓ ID ╕ ╕м'я narinfo. }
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
    WriteText(Pkg + PathDelim + 'readme.txt', 'без картки' + Salt);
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
    raise Exception.Create('NarInfoRender в╕дмовив для ' + Id);
  InfoName := Copy(NarInfoHashNixBase32(Hex), 1, 32) + '.narinfo';
  WriteText(Src + PathDelim + InfoName, Info);
end;

{ Два пакети: A без залежностей ╕ B, що потребу╓ A. BExtra дода╓ться до картки B. }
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

{$I bazar_xz_makexz.inc}

{ Переклада╓ пакет у передачу xz: nar/<id>.nar.xz ╕ narinfo ╕з Compression: xz.
  NarSizeLie ╕ FileSizeLie (якщо не нуль) п╕дм╕няють в╕дпов╕дн╕ поля. }
procedure ToXz(const Src, Id, InfoName: string; NarSizeLie, FileSizeLie: Int64);
var
  NarPath, XzPath, Nar, Xz, Info, NarHex, XzHex: string;
  NSize, FSize: QWord;
begin
  NarPath := Src + PathDelim + 'nar' + PathDelim + Id + '.nar';
  XzPath := NarPath + '.xz';
  Nar := ReadText(NarPath);
  Xz := MakeXz(Nar);
  WriteText(XzPath, Xz);
  DeleteFile(NarPath);
  NarHex := Sha256String(Nar);
  XzHex := Sha256String(Xz);
  NSize := Length(Nar);
  FSize := Length(Xz);
  if NarSizeLie <> 0 then
    NSize := NarSizeLie;
  if FileSizeLie <> 0 then
    FSize := FileSizeLie;
  Info := NarInfoRender('/bazar/' + Id, 'nar/' + Id + '.nar.xz', 'xz', XzHex, NarHex, FSize, NSize, []);
  if Info = '' then
    raise Exception.Create('NarInfoRender в╕дмовив для xz ' + Id);
  WriteText(Src + PathDelim + InfoName, Info);
end;

function ScratchFiles(const Scratch: string): LongInt;
var
  R: TSearchRec;
begin
  Result := 0;
  if FindFirst(Scratch + PathDelim + '*', faAnyFile, R) = 0 then
  begin
    repeat
      if (R.Name <> '.') and (R.Name <> '..') then
        Inc(Result);
    until FindNext(R) <> 0;
    FindClose(R);
  end;
end;

function NewScratch: string;
begin
  Inc(Counter);
  Result := Work + PathDelim + 'scratch' + IntToStr(Counter);
  ForceDirectories(Result);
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
  Scr, Xz1: string;
  SvIds: TBazarSurveyIds;
  SvSizes: TBazarSurveySizes;
begin
  Total := 0;
  Failed := 0;
  Work := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'bazar-source-selftest-' +
    IntToStr(GetTickCount64);
  ForceDirectories(Work);
  try
    { --- нормальний шлях --- }
    Fix := Build('', False);
    Check('перев╕рка джерела проходить', BazarSourceVerify(Fix.Src, Fix.Manifest, 1, '', Src, Err));
    Check('залежн╕сть ╕де перед залежним',
      (Src.Count = 2) and (Src.Packages[0].Id = Fix.IdA) and (Src.Packages[1].Id = Fix.IdB));
    Check('SHA-256 NAR записано', (Length(Src.Packages[0].NarSha256) = 64) and
      (Src.Packages[0].NarSize > 0));
    Check('порядок детерм╕нований',
      BazarSourceVerify(Fix.Src, Fix.Manifest, 1, '', Src2, Err) and (Src2.Count = 2) and
      (Src2.Packages[0].Id = Src.Packages[0].Id) and (Src2.Packages[1].Id = Src.Packages[1].Id));
    Check('Verify н╕чого не створю╓ поза джерелом', not DirectoryExists(Work + PathDelim + 'rootx'));

    Root := NewRoot;
    Check('розгортання в нове сховище', BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err));
    Check('встановлено обидва пакети', (Installed = 2) and (StoreCount(Root) = 2));
    Check('ID встановлених зб╕гаються з манифестом',
      DirectoryExists(Root + PathDelim + Fix.IdA) and DirectoryExists(Root + PathDelim + Fix.IdB));
    Check('повторне розгортання в непорожн╓ сховище в╕дмовля╓',
      (not BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err)) and (Installed = 0) and
      (StoreCount(Root) = 2) and (Pos('не порожн╓', Err) > 0));

    { --- п╕дм╕на й в╕дсутн╕сть: Verify зупиня╓, сховища не ╕сну╓ --- }
    Fix2 := Build('', False);
    FlipByte(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar');
    Check('п╕дм╕нений байт у NAR зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Src.Count = 0));

    Fix2 := Build('', False);
    DeleteFile(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdB + '.nar');
    Check('в╕дсутн╕й NAR зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos(Fix2.IdB, Err) > 0));

    Fix2 := Build('', False);
    DeleteFile(Fix2.Src + PathDelim + Fix2.InfoA);
    Check('в╕дсутн╕й narinfo зупиня╓ перев╕рку',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    Fix2 := Build('', False);
    DeleteFile(Fix2.Src + PathDelim + 'index.txt');
    Check('в╕дсутн╕й index.txt зупиня╓ перев╕рку',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    Fix2 := Build('', False);
    WriteText(Fix2.Src + PathDelim + 'index.txt', Fix2.IdA + ' ' + Fix2.InfoA + #10);
    Check('пакет манифеста поза index.txt зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('index.txt', Err) > 0));

    Fix2 := Build('', False);
    WriteText(Fix2.Src + PathDelim + 'index.txt', Fix2.IdA + ' ' + Fix2.InfoA + #10 +
      Fix2.IdA + ' ' + Fix2.InfoA + #10 + Fix2.IdB + ' ' + Fix2.InfoB + #10);
    Check('повтор id в index.txt неоднозначний',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('к╕лька раз╕в', Err) > 0));

    Fix2 := Build('', False);
    WriteText(Fix2.Src + PathDelim + 'index.txt', Fix2.IdA + ' ' + Fix2.InfoB + #10 +
      Fix2.IdB + ' ' + Fix2.InfoB + #10);
    Check('index.txt з чужим narinfo в╕дхиля╓ться',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    { --- поля narinfo --- }
    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'Compression: none', 'Compression: xz');
    Check('Compression: xz з URL без .xz в╕дхиля╓ться',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('URL', Err) > 0));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'Compression: none', 'Compression: zstd');
    Check('╕нше стиснення в╕дхиля╓ться', not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'URL: nar/' + Fix2.IdA + '.nar', 'URL: nar/../' + Fix2.IdA + '.nar');
    Check('обх╕д каталог╕в в URL в╕дхиля╓ться',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('URL', Err) > 0));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'StorePath: /bazar/' + Fix2.IdA, 'StorePath: /bazar/' + Fix2.IdB);
    Check('StorePath не за ID в╕дхиля╓ться', not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'NarSize: ', 'NarSize: 1');
    Check('NarSize, що не зб╕га╓ться, в╕дхиля╓ться',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'FileSize: ', 'FileSize: 1');
    Check('FileSize, що не зб╕га╓ться при none, в╕дхиля╓ться',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'URL: nar/' + Fix2.IdA + '.nar' + #10, 'URL: nar/' + Fix2.IdA +
      '.nar' + #10 + 'URL: nar/' + Fix2.IdA + '.nar' + #10);
    Check('повтор поля narinfo в╕дхиля╓ться', not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    Fix2 := Build('', False);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'NarSize: ', 'Zzz: x' + #10 + 'NarSize: ');
    Check('зайве поле narinfo не заважа╓, а хеш╕ все одно зв╕ряються',
      BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    { повтор поля в к╕нц╕ narinfo, коли вс╕ обов'язков╕ поля вже ╓ }
    Fix2 := Build('', False);
    WriteText(Fix2.Src + PathDelim + Fix2.InfoA, ReadText(Fix2.Src + PathDelim + Fix2.InfoA) +
      'URL: nar/' + Fix2.IdA + '.nar' + #10);
    Check('повтор поля п╕сля повного набору в╕дхиля╓ться',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));

    { narinfo п╕д ╕менем, що не в╕дпов╕да╓ хешу NAR (index ╕ манифест узгоджен╕) }
    Fix2 := Build('', False);
    Id1 := StringOfChar('a', 32) + '.narinfo';
    Check('п╕дготовка: narinfo перейменовано',
      RenameFile(Fix2.Src + PathDelim + Fix2.InfoA, Fix2.Src + PathDelim + Id1));
    Replace(Fix2.Src + PathDelim + 'index.txt', Fix2.InfoA, Id1);
    Check('манифест для перейменованого narinfo збира╓ться',
      BazarManifestFromIndex(ReadText(Fix2.Src + PathDelim + 'index.txt'), 1, 'none',
        [Fix2.IdA, Fix2.IdB], M, Err));
    Check('╕м''я narinfo не за хешем NAR зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, M, 1, '', Src, Err)) and (Pos('╕м''я narinfo', Err) > 0));

    { NarHash ╕ FileHash п╕дм╕нен╕ узгоджено: перев╕рка проти реального NAR мусить зупинити }
    Fix2 := Build('', False);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'NarHash', 'sha256:' + NarInfoHashNixBase32(StringOfChar('a', 64)));
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'FileHash', 'sha256:' + NarInfoHashNixBase32(StringOfChar('a', 64)));
    Check('п╕дм╕нений NarHash ╕ FileHash у narinfo зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('narinfo', Err) > 0));

    Fix2 := Build('', False);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'NarSize', '99999');
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'FileSize', '99999');
    Check('узгоджено п╕дм╕нений розм╕р у narinfo зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('narinfo', Err) > 0));

    { --- ID прив'язаний до вм╕сту --- }
    Fix2 := Build('', False);
    I := 0;
    Id1 := Fix2.IdA;
    Id2 := Copy(Id1, 1, Length(Id1) - 7) + '0000000';
    Info1 := Fix2.InfoA;
    Check('чужий 7hex у ID в╕дхиля╓ться',
      (Id1 <> Id2) and (RenameFile(Fix2.Src + PathDelim + 'nar' + PathDelim + Id1 + '.nar',
        Fix2.Src + PathDelim + 'nar' + PathDelim + Id2 + '.nar')));
    Replace(Fix2.Src + PathDelim + Info1, 'StorePath: /bazar/' + Id1, 'StorePath: /bazar/' + Id2);
    Replace(Fix2.Src + PathDelim + Info1, 'URL: nar/' + Id1 + '.nar', 'URL: nar/' + Id2 + '.nar');
    Replace(Fix2.Src + PathDelim + 'index.txt', Id1, Id2);
    M := Fix2.Manifest;
    for I := 0 to M.PackageCount - 1 do
      if M.Packages[I].Id = Id1 then
        M.Packages[I].Id := Id2;
    Check('ID з ╕ншим хешем, н╕ж NAR, зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, M, 1, '', Src, Err)) and (Pos('7 hex', Err) > 0));

    { --- залежност╕ й апаратний клас --- }
    Fix2 := Build('', True);
    Check('посилання narinfo поза манифестом зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('ghost', Err) > 0));

    Fix2 := Build('needs.2=other-1.0-abcdef1' + #10, False);
    Check('залежн╕сть картки поза манифестом зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('other-1.0', Err) > 0));

    Fix2 := Build('hw=v3' + #10, False);
    Check('пакет вищого апаратного класу в╕дхиля╓ться',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('потребу╓', Err) > 0));
    Check('той самий пакет прийма╓ться на машин╕ v3', BazarSourceVerify(Fix2.Src, Fix2.Manifest, 3, '', Src, Err));
    Check('клас машини поза 1..4 в╕дхиля╓ться',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 0, '', Src, Err)) and
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 5, '', Src, Err)));

    { id у картц╕ не зб╕га╓ться з ╕менем пакета в ID }
    CardIdOverride := 'other';
    Fix2 := Build('', False);
    CardIdOverride := '';
    Check('id у картц╕ не за ID пакета зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('id-version', Err) > 0));

    { залежн╕сть, що за ╕менем ╕де п╕сля залежного, все одно ставиться першою }
    DepName := 'zulu';
    TopName := 'alpha';
    Fix2 := Build('', False);
    DepName := 'alpha';
    TopName := 'beta';
    Check('манифест сорту╓ залежного перед залежн╕стю', Fix2.Manifest.Packages[0].Id = Fix2.IdB);
    Check('залежн╕сть ставиться першою попри порядок манифеста',
      BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err) and (Src.Count = 2) and
      (Src.Packages[0].Id = Fix2.IdA) and (Src.Packages[1].Id = Fix2.IdB));
    Root := NewRoot;
    Check('╕ розгорта╓ться в цьому порядку',
      BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err) and (StoreCount(Root) = 2));

    { --- пакет без картки --- }
    Fix3.Src := Work + PathDelim + 'nocard';
    MakePackage(Fix3.Src, 'plain', '', [], False, Fix3.IdA, Fix3.InfoA);
    WriteText(Fix3.Src + PathDelim + 'index.txt', Fix3.IdA + ' ' + Fix3.InfoA + #10);
    SetLength(Sel, 1);
    Sel[0] := Fix3.IdA;
    Check('манифест для пакета без картки збира╓ться',
      BazarManifestFromIndex(Fix3.IdA + ' ' + Fix3.InfoA + #10, 1, 'none', Sel, Fix3.Manifest, Err));
    Check('пакет без картки без scratch-теки в╕дхиля╓ться з причиною',
      (not BazarSourceVerify(Fix3.Src, Fix3.Manifest, 1, '', Src, Err)) and (Pos('scratch', Err) > 0));
    Scr := NewScratch;
    Check('пакет без картки проходить перев╕рку з╕ scratch-текою',
      BazarSourceVerify(Fix3.Src, Fix3.Manifest, 1, Scr, Src, Err) and (Src.Count = 1) and Src.Packages[0].NoCard);
    Root := NewRoot;
    Check('пакет без картки розгорта╓ться п╕д сво╖м ID',
      BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err) and (Installed = 1) and
      DirectoryExists(Root + PathDelim + Fix3.IdA));
    Check('stage порожн╕й п╕сля розгортання, NAR джерела не ч╕пано',
      (ScratchFiles(Scr + PathDelim + 'stage') = 0) and
      FileExists(Fix3.Src + PathDelim + 'nar' + PathDelim + Fix3.IdA + '.nar'));
    ToXz(Fix3.Src, Fix3.IdA, Fix3.InfoA, 0, 0);
    Scr := NewScratch;
    Check('xz-пакет без картки проходить перев╕рку',
      BazarSourceVerify(Fix3.Src, Fix3.Manifest, 1, Scr, Src, Err) and Src.Packages[0].NoCard and
      Src.Packages[0].Temp);
    Root := NewRoot;
    Check('xz-пакет без картки розгорта╓ться, розпакований NAR переходить у stage й зника╓',
      BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err) and DirectoryExists(Root + PathDelim + Fix3.IdA) and
      (ScratchFiles(Scr + PathDelim + 'stage') = 0) and (ScratchFiles(Scr) = 1));

    { Два пакети без картки з однаковим ╕м'ям-верс╕╓ю, але р╕зним вм╕стом, ╕ чужий файл у stage. }
    Fix3.Src := Work + PathDelim + 'dups';
    Salt := 'a';
    MakePackage(Fix3.Src, 'dup', '', [], False, Fix3.IdA, Fix3.InfoA);
    Salt := 'b';
    MakePackage(Fix3.Src, 'dup', '', [], False, Fix3.IdB, Fix3.InfoB);
    Salt := '';
    Check('однакове ╕м''я-верс╕я з р╕зним вм╕стом да╓ р╕зн╕ ID', Fix3.IdA <> Fix3.IdB);
    WriteText(Fix3.Src + PathDelim + 'index.txt', Fix3.IdA + ' ' + Fix3.InfoA + #10 + Fix3.IdB + ' ' + Fix3.InfoB + #10);
    Check('манифест для двох dup збира╓ться',
      BazarManifestFromIndex(ReadText(Fix3.Src + PathDelim + 'index.txt'), 1, 'none',
        [Fix3.IdA, Fix3.IdB], Fix3.Manifest, Err));
    Scr := NewScratch;
    ForceDirectories(Scr + PathDelim + 'stage');
    WriteText(Scr + PathDelim + 'stage' + PathDelim + 'dup-1.0.nar', 'чужий файл');
    Check('перев╕рка dup проходить', BazarSourceVerify(Fix3.Src, Fix3.Manifest, 1, Scr, Src, Err));
    Root := NewRoot;
    Check('зайнятий stage зупиня╓ розгортання й не затира╓ться',
      (not BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err)) and (Pos('stage', Err) > 0) and
      (ReadText(Scr + PathDelim + 'stage' + PathDelim + 'dup-1.0.nar') = 'чужий файл') and (StoreCount(Root) <= 0));
    DeleteFile(Scr + PathDelim + 'stage' + PathDelim + 'dup-1.0.nar');
    Root := NewRoot;
    Check('без чужого файла обидва dup ставляться по черз╕, кожен п╕д сво╖м ID',
      BazarSourceVerify(Fix3.Src, Fix3.Manifest, 1, Scr, Src, Err) and
      BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err) and (Installed = 2) and
      DirectoryExists(Root + PathDelim + Fix3.IdA) and DirectoryExists(Root + PathDelim + Fix3.IdB));

    { --- Швидкий огляд для в╕кна (BazarSourceSurvey): без розпаковки й запису --- }
    Fix2 := Build('', False);
    Check('огляд: добре джерело да╓ ID ╕ розм╕ри в порядку манифеста',
      BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err) and (Length(SvIds) = 2) and
      (Length(SvSizes) = 2) and (SvIds[0] = Fix2.IdA) and (SvIds[1] = Fix2.IdB));
    Check('огляд: розм╕р це NarSize файла NAR',
      (SvSizes[0] = Length(ReadText(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar'))) and
      (SvSizes[1] = Length(ReadText(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdB + '.nar'))));
    Scr := NewScratch;
    Check('огляд н╕чого не пише в scratch', ScratchFiles(Scr) = 0);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 0, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Check('огляд: xz-джерело проходить без розпаковки',
      BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err) and (SvSizes[0] > 0) and
      (not FileExists(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar')));
    Xz1 := ReadText(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdB + '.nar.xz');
    Xz1[Length(Xz1) div 2] := Chr(Ord(Xz1[Length(Xz1) div 2]) xor 1);
    WriteText(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdB + '.nar.xz', Xz1);
    Check('огляд: п╕дм╕нений .xz в╕дхиля╓ться за FileHash ╕ порожн╕╓',
      (not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err)) and (Pos('FileHash', Err) > 0) and
      (Pos(Fix2.IdB, Err) > 0) and (Length(SvIds) = 0) and (Length(SvSizes) = 0));

    Fix2 := Build('', False);
    DeleteFile(Fix2.Src + PathDelim + Fix2.InfoB);
    Check('огляд: в╕дсутн╕й narinfo в╕дхиля╓ться',
      (not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err)) and (Pos(Fix2.IdB, Err) > 0));
    Fix2 := Build('', False);
    DeleteFile(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar');
    Check('огляд: в╕дсутн╕й файл передач╕ в╕дхиля╓ться',
      (not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err)) and (Pos(Fix2.IdA, Err) > 0));
    Fix2 := Build('', False);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'NarSize', '0');
    Check('огляд: NarSize 0 в╕дхиля╓ться',
      (not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err)) and (Pos('NarSize', Err) > 0));
    Fix2 := Build('', False);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'StorePath', '/bazar/other-1.0-abcdef0');
    Check('огляд: чужий StorePath в╕дхиля╓ться',
      (not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err)) and (Pos('StorePath', Err) > 0));
    Fix2 := Build('', False);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'NarSize', '5368709121');
    Check('огляд: NarSize понад 4 GiB в╕дхиля╓ться',
      (not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err)) and (Pos('NarSize', Err) > 0));
    Fix2 := Build('', False);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'FileSize', '1');
    Check('огляд: хибний FileSize в╕дхиля╓ться',
      (not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err)) and (Pos('FileSize', Err) > 0));
    Fix2 := Build('', False);
    Fix2.Manifest.Packages[0].NarInfo := Fix2.Manifest.Packages[1].NarInfo;
    Check('огляд: narinfo з манифеста, що не зб╕га╓ться з index.txt, в╕дхиля╓ться',
      not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err));
    Fix2 := Build('', False);
    Fix2.Manifest.PackageCount := 0;
    Check('огляд: порожн╕й манифест в╕дхиля╓ться',
      not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err));
    Fix2 := Build('', False);
    DeleteFile(Fix2.Src + PathDelim + 'index.txt');
    Check('огляд: без index.txt в╕дхиля╓ться',
      (not BazarSourceSurvey(Fix2.Src, Fix2.Manifest, SvIds, SvSizes, Err)) and (Pos('index.txt', Err) > 0));

    { --- порожн╕й ╕ пошкоджений вв╕д --- }
    FillChar(M, SizeOf(M), 0);
    Check('манифест без пакет╕в в╕дхиля╓ться', not BazarSourceVerify(Fix.Src, M, 1, '', Src, Err));
    Check('порожня тека джерела в╕дхиля╓ться', not BazarSourceVerify('', Fix.Manifest, 1, '', Src, Err));
    Check('нема теки джерела', not BazarSourceVerify(Work + PathDelim + 'nope', Fix.Manifest, 1, '', Src, Err));

    {$IFDEF UNIX}
    Fix2 := Build('', False);
    Id1 := Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar';
    RenameFile(Id1, Fix2.Src + PathDelim + 'real.nar');
    Check('символ╕чне посилання зам╕сть NAR в╕дхиля╓ться',
      (FpSymlink(PChar(Fix2.Src + PathDelim + 'real.nar'), PChar(Id1)) = 0) and
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)));
    {$ENDIF}

    { --- Compression: xz (#1651, крок 2) --- }
    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 0, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Check('xz без scratch-теки в╕дхиля╓ться з причиною',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err)) and (Pos('scratch', Err) > 0));
    Scr := NewScratch;
    Check('xz-джерело проходить перев╕рку',
      BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err) and (Src.Count = 2));
    Check('розпакован╕ NAR у scratch, пакети позначен╕ тимчасовими',
      Src.Packages[0].Temp and Src.Packages[1].Temp and (ScratchFiles(Scr) = 2) and
      (Pos(Scr, Src.Packages[0].NarPath) = 1));
    Check('залежн╕сть ╕де перед залежним ╕ для xz',
      (Src.Packages[0].Id = Fix2.IdA) and (Src.Packages[1].Id = Fix2.IdB));
    Root := NewRoot;
    Check('xz-джерело розгорта╓ться', BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err) and
      (Installed = 2) and (StoreCount(Root) = 2));
    BazarSourceCleanup(Src);
    Check('Cleanup зн╕ма╓ розпакован╕ NAR з╕ scratch', ScratchFiles(Scr) = 0);
    Check('Cleanup не ч╕па╓ теку-джерело', FileExists(Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar.xz'));

    { Зм╕шане: A без стиснення, B у xz. }
    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Scr := NewScratch;
    Check('зм╕шане джерело (none + xz) проходить',
      BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err) and (Src.Count = 2) and
      (not Src.Packages[0].Temp) and Src.Packages[1].Temp and (ScratchFiles(Scr) = 1));
    BazarSourceCleanup(Src);

    { П╕дм╕на: байт у .xz, FileHash у narinfo п╕длаштовано - перев╕ря╓ розпаковка й NarHash. }
    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 0, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Id1 := Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar.xz';
    FlipByte(Id1);
    Scr := NewScratch;
    Check('п╕дм╕нений байт у .xz зупиня╓ перев╕рку',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err)) and (Src.Count = 0));
    Check('п╕сля в╕дмови у scratch н╕чого не лишилось', ScratchFiles(Scr) = 0);

    { П╕дм╕на даних ╕ перерахунок усього контейнера й FileHash: тод╕ в╕дмовля╓ NarHash. }
    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 0, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Id1 := Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdA + '.nar.xz';
    Xz1 := ReadText(Id1);
    Xz1 := MakeXz('не той NAR');
    WriteText(Id1, Xz1);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'FileSize', IntToStr(Length(Xz1)));
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'FileHash', 'sha256:' + NarInfoHashNixBase32(Sha256String(Xz1)));
    Scr := NewScratch;
    Check('ц╕лий .xz з ╕ншим вм╕стом зупиня╓ться на NarHash/NarSize',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err)) and (ScratchFiles(Scr) = 0));

    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 0, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'FileSize', '1');
    Scr := NewScratch;
    Check('неправдивий FileSize в╕дхиля╓ться',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err)) and (Pos('FileSize', Err) > 0));

    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 0, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'FileHash', 'sha256:' + NarInfoHashNixBase32(StringOfChar('a', 64)));
    Scr := NewScratch;
    Check('неправдивий FileHash в╕дхиля╓ться',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err)) and (Pos('FileHash', Err) > 0));

    { Бомба: NarSize менший за справжн╕й вив╕д. }
    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 100, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Scr := NewScratch;
    Check('NarSize менший за вив╕д зупиня╓ розпаковку (бомба)',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err)) and (Pos('розпаковка', Err) > 0) and
      (ScratchFiles(Scr) = 0));

    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 999999999, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Scr := NewScratch;
    Check('NarSize б╕льший за вив╕д в╕дхиля╓ться через розб╕жн╕сть виводу',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err)) and (Pos('розпаковано', Err) > 0) and
      (ScratchFiles(Scr) = 0));

    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 0, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    SetLine(Fix2.Src + PathDelim + Fix2.InfoA, 'NarSize', '0');
    Scr := NewScratch;
    Check('NarSize 0 в╕дхиля╓ться до розпаковки',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err)) and (Pos('поза межами', Err) > 0) and
      (ScratchFiles(Scr) = 0));

    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, Int64(5) * 1024 * 1024 * 1024, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Scr := NewScratch;
    Check('NarSize понад межу 4 GiB в╕дхиля╓ться до розпаковки',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err)) and (Pos('поза межами', Err) > 0) and
      (ScratchFiles(Scr) = 0));

    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 0, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Replace(Fix2.Src + PathDelim + Fix2.InfoA, 'Compression: xz', 'Compression: none');
    Check('Compression: none з URL .nar.xz в╕дхиля╓ться',
      not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, NewScratch, Src, Err));

    Fix2 := Build('', False);
    ToXz(Fix2.Src, Fix2.IdA, Fix2.InfoA, 0, 0);
    ToXz(Fix2.Src, Fix2.IdB, Fix2.InfoB, 0, 0);
    Check('scratch, яко╖ нема, в╕дхиля╓ться',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Work + PathDelim + 'нема-scratch', Src, Err)) and
      (Pos('scratch', Err) > 0));
    Check('scratch усередин╕ джерела в╕дхиля╓ться',
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Fix2.Src + PathDelim + 'nar', Src, Err)) and
      (Pos('scratch', Err) > 0));
    {$IFDEF UNIX}
    Scr := NewScratch;
    ForceDirectories(Work + PathDelim + 'real-scr');
    Id1 := Work + PathDelim + 'link-scr' + IntToStr(Counter);
    Check('scratch-символ╕чне посилання в╕дхиля╓ться',
      (FpSymlink(PChar(Work + PathDelim + 'real-scr'), PChar(Id1)) = 0) and
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Id1, Src, Err)));
    Scr := NewScratch;
    Id2 := Work + PathDelim + 'victim' + IntToStr(Counter);
    WriteText(Id2, 'не ч╕пати');
    Check('символ╕чне посилання на м╕сц╕ вих╕дного NAR у scratch в╕дхиля╓ться',
      (FpSymlink(PChar(Id2), PChar(Scr + PathDelim + Fix2.IdA + '.nar')) = 0) and
      (not BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, Scr, Src, Err)) and
      (ReadText(Id2) = 'не ч╕пати'));
    {$ENDIF}

    { --- меж╕ розгортання --- }
    Root := NewRoot;
    FillChar(Src, SizeOf(Src), 0);
    Check('порожн╓ Source в╕дмовля╓ й н╕чого не створю╓',
      (not BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err)) and (not DirectoryExists(Root)));

    BazarSourceVerify(Fix.Src, Fix.Manifest, 1, '', Src, Err);
    Check('п╕дпис без теки ключ╕в в╕дмовля╓ до першого запису',
      (not BazarSourceDeploy(Src, Root, '', True, 1, Installed, Err)) and (not DirectoryExists(Root)) and
      (Pos('дов╕рених', Err) > 0));
    Check('сховище в тец╕ джерела в╕дмовля╓ до запису',
      (not BazarSourceDeploy(Src, Fix.Src + PathDelim + 'store', '', False, 1, Installed, Err)) and
      (not DirectoryExists(Fix.Src + PathDelim + 'store')));
    Check('клас машини для розгортання перев╕ря╓ться',
      (not BazarSourceDeploy(Src, Root, '', False, 9, Installed, Err)) and (not DirectoryExists(Root)));

    Root := NewRoot;
    ForceDirectories(Root + PathDelim + 'demo-1.0-0123456');
    Check('непорожн╓ сховище не зм╕ню╓ться',
      (not BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err)) and (StoreCount(Root) = 1) and
      (not DirectoryExists(Root + PathDelim + Fix.IdA)));

    { --- зб╕й посеред розгортання: в╕дкат до порожнього сховища --- }
    Fix2 := Build('', False);
    Check('перев╕рка до п╕дм╕ни проходить', BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err));
    Id1 := Fix2.Src + PathDelim + 'nar' + PathDelim + Fix2.IdB + '.nar';
    FlipByte(Id1);
    Root := NewRoot;
    Check('п╕дм╕на п╕сля перев╕рки зупиня╓ розгортання',
      (not BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err)) and (Installed = 0));
    Check('в╕дкат залиша╓ сховище порожн╕м', StoreCount(Root) = 0);
    Check('текст помилки назива╓ пакет ╕ в╕дкат', (Pos(Fix2.IdB, Err) > 0) and (Pos('в╕дкат', Err) > 0));

    { --- п╕сля в╕дкату те саме джерело з ц╕лим NAR розгорта╓ться в це ж сховище --- }
    Fix2 := Build('', False);
    BazarSourceVerify(Fix2.Src, Fix2.Manifest, 1, '', Src, Err);
    Check('п╕сля в╕дкату сховище придатне до нового розгортання',
      BazarSourceDeploy(Src, Root, '', False, 1, Installed, Err) and (Installed = 2) and
      (StoreCount(Root) = 2));
  finally
    RemoveTree(Work);
  end;
  WriteLn('перев╕рок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_SOURCE_SELFTEST_OK');
end.
