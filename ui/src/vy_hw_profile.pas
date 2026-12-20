{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Проф╕ль зал╕за з evidence.json (wsm-profile-evidence/2), розб╕р на FPC.

  Модуль лише розбира╓ текст ╕ з╕ставля╓: н╕чого не чита╓ з диска й не пише.
  Чого в╕н НЕ перев╕ря╓, названо вголос, а не приховано: контрольн╕ суми артефакт╕в (sha256)
  тут не зв╕ряються, бо без перев╕рено╖ реал╕зац╕╖ SHA-256 краще не вдавати перев╕рку.
  Тому HwProfileNotAssessed завжди м╕стить це застереження.

  З╕ставлення з машиною ╕де за hardware_signature.pci_ids: пари vendor:device у нижньому
  рег╕стр╕ проти modalias пристро╖в PCI, як╕ бачить ядро (match all, за замовчуванням, або any).
}
unit vy_hw_profile;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_install_hw;

type
  THwProfileInfo = record
    Slug: string;
    ReportId: string;
    VerifiedOn: string;
    PassCount: LongInt;
    PciIds: THwTextArray;        { з hardware_signature }
    MatchAny: Boolean;
    KnownLimitations: THwTextArray;
    NotAssessed: THwTextArray;
    HasTargetDisk: Boolean;      { необов'язкове target_disk: де проф╕ль перев╕рено }
    DiskModel: string;
    DiskSize: Int64;
  end;

{ '' якщо докази придатн╕, ╕накше причина укра╖нською. }
function HwProfileCheck(const Json: string; out Info: THwProfileInfo): string;

{ 'pci:v00001AF4d00001043...' -> '1af4:1043'; '' якщо це не PCI. }
function HwPciIdOf(const Modalias: string): string;

{ Чи п╕дпис проф╕лю зб╕га╓ться з пристроями (modalias ус╕х шин; не PCI пропускаються). }
function HwProfileMatches(const Info: THwProfileInfo; const Modaliases: THwTextArray): Boolean;

{ Оц╕ню╓ ╕дентичн╕сть диск╕в за target_disk проф╕лю: модель (без урахування рег╕стру й крайн╕х
  проб╕л╕в) ╕ розм╕р мусять зб╕гтися. Без target_disk диски лишаються неоц╕неними, бо проф╕ль не
  каже, який диск оч╕ку╓ться. Зн╕мн╕ диски н╕коли не зб╕гаються. }
procedure HwProfileEvaluateDisks(const Info: THwProfileInfo; var Snap: THwSnapshot);

{ Вносить проф╕ль у зн╕мок. Matches: чи п╕дпис зб╕гся з зал╕зом ц╕╓╖ машини. }
procedure HwProfileApply(const Info: THwProfileInfo; const Source: string; Matches: Boolean;
  var Snap: THwSnapshot);

implementation

uses
  SysUtils, fpjson, jsonparser;

function ObjStr(O: TJSONObject; const Key: string): string;
var
  D: TJSONData;
begin
  Result := '';
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType = jtString) then
    Result := D.AsString;
end;

function IsHex(const S: string; N: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := Length(S) = N;
  if Result then
    for I := 1 to N do
      if not (S[I] in ['0'..'9', 'a'..'f']) then
        Exit(False);
end;

function SlugOk(const S: string): Boolean;
var
  I, Slash: LongInt;
  Prev: Char;
begin
  Slash := Pos('/', S);
  Result := (Slash > 1) and (Slash < Length(S)) and (Pos('/', Copy(S, Slash + 1, Length(S))) = 0);
  if not Result then
    Exit;
  Prev := '-';
  for I := 1 to Length(S) do
  begin
    if S[I] = '/' then
    begin
      if Prev = '-' then
        Exit(False);
      Prev := '-';
    end
    else if S[I] = '-' then
    begin
      if Prev = '-' then
        Exit(False);
      Prev := '-';
    end
    else if S[I] in ['a'..'z', '0'..'9'] then
      Prev := 'x'
    else
      Exit(False);
  end;
  Result := Prev <> '-';
end;

function StringList(O: TJSONObject; const Key: string; out Items: THwTextArray; MinCount: LongInt): string;
var
  D: TJSONData;
  A: TJSONArray;
  I: LongInt;
begin
  Items := nil;
  Result := '';
  D := O.Find(Key);
  if (D = nil) or (D.JSONType <> jtArray) then
    Exit('нема╓ масиву ' + Key);
  A := TJSONArray(D);
  if A.Count < MinCount then
    Exit(Key + ' порожн╕й');
  SetLength(Items, A.Count);
  for I := 0 to A.Count - 1 do
  begin
    if (A.Items[I].JSONType <> jtString) or (Trim(A.Items[I].AsString) = '') then
      Exit(Key + ': елемент ' + IntToStr(I) + ' не ╓ непорожн╕м рядком');
    Items[I] := A.Items[I].AsString;
  end;
end;

function SafeRelPath(const P: string): Boolean;
begin
  Result := (P <> '') and (P[1] <> '/') and (P[1] <> '\') and (Pos('..', P) = 0) and (Pos(':', P) = 0);
end;

function HwProfileCheck(const Json: string; out Info: THwProfileInfo): string;
var
  Data, D: TJSONData;
  Root, Prof, Sig, Fn, Art: TJSONObject;
  A: TJSONArray;
  I: LongInt;
  Seen: string;
  P: string;
begin
  Info := Default(THwProfileInfo);
  Data := nil;
  try
    try
      Data := GetJSON(Json);
    except
      on Exception do
        Exit('evidence.json не чита╓ться повн╕стю');
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
      Exit('evidence.json не ╓ JSON-об''╓ктом');
    Root := TJSONObject(Data);

    if ObjStr(Root, 'schema') <> 'wsm-profile-evidence/2' then
      Exit('неп╕дтримувана схема доказ╕в "' + ObjStr(Root, 'schema') + '" (потр╕бна wsm-profile-evidence/2)');
    D := Root.Find('profile');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit('нема╓ profile');
    Prof := TJSONObject(D);
    Info.Slug := ObjStr(Prof, 'slug');
    if not SlugOk(Info.Slug) then
      Exit('slug проф╕лю не ма╓ вигляду vendor/model');
    if (ObjStr(Prof, 'vendor') = '') or (ObjStr(Prof, 'model') = '') then
      Exit('в profile нема╓ vendor або model');
    Info.ReportId := ObjStr(Root, 'report_id');
    if Length(Info.ReportId) < 8 then
      Exit('нема╓ report_id, на який посилаються докази');
    Info.VerifiedOn := ObjStr(Root, 'verified_on');
    if Info.VerifiedOn = '' then
      Exit('нема╓ verified_on');

    D := Root.Find('verified_functions');
    if (D = nil) or (D.JSONType <> jtArray) or (TJSONArray(D).Count = 0) then
      Exit('нема╓ verified_functions');
    A := TJSONArray(D);
    Info.PassCount := 0;
    for I := 0 to A.Count - 1 do
    begin
      if A.Items[I].JSONType <> jtObject then
        Exit('verified_functions: елемент ' + IntToStr(I) + ' не ╓ об''╓ктом');
      Fn := TJSONObject(A.Items[I]);
      if ObjStr(Fn, 'name') = '' then
        Exit('verified_functions: функц╕я без назви');
      P := ObjStr(Fn, 'status');
      if (P <> 'pass') and (P <> 'fail') and (P <> 'not-assessed') then
        Exit('verified_functions: статус "' + P + '" не з перел╕ку');
      if P = 'pass' then
        Inc(Info.PassCount);
    end;
    if Info.PassCount = 0 then
      Exit('жодна функц╕я не ма╓ статусу pass: це г╕потеза, не докази');

    P := StringList(Root, 'known_limitations', Info.KnownLimitations, 0);
    if P <> '' then
      Exit(P);
    P := StringList(Root, 'not_assessed', Info.NotAssessed, 1);
    if P <> '' then
      Exit(P);

    D := Root.Find('profile_source');
    if (D = nil) or (D.JSONType <> jtObject) or (TJSONObject(D).Find('path') = nil) or
       (ObjStr(TJSONObject(D), 'path') <> 'profile.scm') or not IsHex(ObjStr(TJSONObject(D), 'sha256'), 64) then
      Exit('нема╓ profile_source з profile.scm ╕ sha256');

    D := Root.Find('artifacts');
    if (D = nil) or (D.JSONType <> jtArray) then
      Exit('нема╓ artifacts');
    A := TJSONArray(D);
    Seen := #10;
    for I := 0 to A.Count - 1 do
    begin
      if A.Items[I].JSONType <> jtObject then
        Exit('artifacts: елемент ' + IntToStr(I) + ' не ╓ об''╓ктом');
      Art := TJSONObject(A.Items[I]);
      P := ObjStr(Art, 'path');
      if not SafeRelPath(P) then
        Exit('artifacts: небезпечний шлях "' + P + '"');
      if Pos(#10 + P + #10, Seen) > 0 then
        Exit('artifacts: шлях "' + P + '" повторю╓ться');
      Seen := Seen + P + #10;
      if not IsHex(ObjStr(Art, 'sha256'), 64) then
        Exit('artifacts: у "' + P + '" нема╓ коректного sha256');
    end;

    D := Root.Find('hardware_signature');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit('нема╓ hardware_signature: проф╕ль не можна з╕ставити ╕з зал╕зом автоматично');
    Sig := TJSONObject(D);
    P := StringList(Sig, 'pci_ids', Info.PciIds, 1);
    if P <> '' then
      Exit('hardware_signature: ' + P);
    for I := 0 to High(Info.PciIds) do
      if not ((Length(Info.PciIds[I]) = 9) and (Info.PciIds[I][5] = ':') and
              IsHex(Copy(Info.PciIds[I], 1, 4), 4) and IsHex(Copy(Info.PciIds[I], 6, 4), 4)) then
        Exit('hardware_signature: "' + Info.PciIds[I] + '" не ма╓ вигляду vvvv:dddd у нижньому рег╕стр╕');
    P := ObjStr(Sig, 'match');
    if (P <> '') and (P <> 'all') and (P <> 'any') then
      Exit('hardware_signature.match ма╓ бути all або any');
    Info.MatchAny := P = 'any';

    D := Root.Find('target_disk');
    if D <> nil then
    begin
      if D.JSONType <> jtObject then
        Exit('target_disk не ╓ об''╓ктом');
      Info.DiskModel := Trim(ObjStr(TJSONObject(D), 'model'));
      D := TJSONObject(D).Find('size_bytes');
      if (Info.DiskModel = '') or (D = nil) or not (D.JSONType in [jtNumber]) or
         (TJSONNumber(D).NumberType <> ntInteger) and (TJSONNumber(D).NumberType <> ntInt64) or
         (D.AsInt64 < 1) then
        Exit('target_disk: потр╕бн╕ model ╕ додатне ц╕ле size_bytes');
      Info.DiskSize := D.AsInt64;
      Info.HasTargetDisk := True;
    end;
    Result := '';
  finally
    Data.Free;
  end;
end;

function HwPciIdOf(const Modalias: string): string;
var
  V, D: string;
begin
  Result := '';
  { pci:vVVVVVVVVdDDDDDDDD...: 'v' на 5-й позиц╕╖, 8 цифр, 'd' на 14-й, 8 цифр }
  if (Copy(Modalias, 1, 4) <> 'pci:') or (Length(Modalias) < 22) or (Modalias[5] <> 'v') or
     (Modalias[14] <> 'd') then
    Exit;
  V := LowerCase(Copy(Modalias, 6, 8));
  D := LowerCase(Copy(Modalias, 15, 8));
  if IsHex(V, 8) and IsHex(D, 8) and (Copy(V, 1, 4) = '0000') and (Copy(D, 1, 4) = '0000') then
    Result := Copy(V, 5, 4) + ':' + Copy(D, 5, 4);
end;

function HwProfileMatches(const Info: THwProfileInfo; const Modaliases: THwTextArray): Boolean;
var
  I, J: LongInt;
  Found: Boolean;
  Id: string;
begin
  if Length(Info.PciIds) = 0 then
    Exit(False);
  for I := 0 to High(Info.PciIds) do
  begin
    Found := False;
    for J := 0 to High(Modaliases) do
    begin
      Id := HwPciIdOf(Modaliases[J]);
      if (Id <> '') and (Id = Info.PciIds[I]) then
      begin
        Found := True;
        Break;
      end;
    end;
    if Info.MatchAny and Found then
      Exit(True);
    if (not Info.MatchAny) and (not Found) then
      Exit(False);
  end;
  Result := not Info.MatchAny;
end;

procedure HwProfileEvaluateDisks(const Info: THwProfileInfo; var Snap: THwSnapshot);
var
  I: LongInt;
begin
  for I := 0 to High(Snap.Disks) do
  begin
    Snap.Disks[I].IdentityEvaluated := Info.HasTargetDisk;
    Snap.Disks[I].IdentityMatched := Info.HasTargetDisk and (not Snap.Disks[I].Removable) and
      (Snap.Disks[I].SizeBytes = Info.DiskSize) and
      (LowerCase(Trim(Snap.Disks[I].Model)) = LowerCase(Info.DiskModel));
  end;
end;

procedure HwProfileApply(const Info: THwProfileInfo; const Source: string; Matches: Boolean;
  var Snap: THwSnapshot);
var
  N: LongInt;
begin
  Snap.ProfileSlug := Info.Slug;
  Snap.ProfileEvidenceSource := Source;
  Snap.ProfileHasEvidence := True;
  Snap.ProfileMatchesReport := Matches;
  Snap.KnownLimitations := Info.KnownLimitations;
  Snap.NotAssessed := Info.NotAssessed;
  { Чесно про меж╕ перев╕рки: сум артефакт╕в тут не зв╕рено. }
  N := Length(Snap.NotAssessed);
  SetLength(Snap.NotAssessed, N + 1);
  Snap.NotAssessed[N] := 'Контрольн╕ суми артефакт╕в проф╕лю не зв╕рено';
end;

end.
