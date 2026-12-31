{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Профіль заліза з evidence.json (wsm-profile-evidence/2), розбір на FPC.

  Модуль лише розбирає текст і зіставляє: нічого не читає з диска й не пише.
  Чого він НЕ перевіряє, названо вголос, а не приховано: контрольні суми артефактів (sha256)
  тут не звіряються, бо без перевіреної реалізації SHA-256 краще не вдавати перевірку.
  Тому HwProfileNotAssessed завжди містить це застереження.

  Зіставлення з машиною іде за hardware_signature.pci_ids: пари vendor:device у нижньому
  регістрі проти modalias пристроїв PCI, які бачить ядро (match all, за замовчуванням, або any).
}
unit vy_hw_profile;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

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
    HasTargetDisk: Boolean;      { необов'язкове target_disk: де профіль перевірено }
    DiskModel: string;
    DiskSize: Int64;
  end;

{ '' якщо докази придатні, інакше причина українською. }
function HwProfileCheck(const Json: string; var Info: THwProfileInfo): string;

{ 'pci:v00001AF4d00001043...' -> '1af4:1043'; '' якщо це не PCI. }
function HwPciIdOf(const Modalias: string): string;

{ Чи підпис профілю збігається з пристроями (modalias усіх шин; не PCI пропускаються). }
function HwProfileMatches(const Info: THwProfileInfo; const Modaliases: THwTextArray): Boolean;

{ Оцінює ідентичність дисків за target_disk профілю: модель (без урахування регістру й крайніх
  пробілів) і розмір мусять збігтися. Без target_disk диски лишаються неоціненими, бо профіль не
  каже, який диск очікується. Знімні диски ніколи не збігаються. }
procedure HwProfileEvaluateDisks(const Info: THwProfileInfo; var Snap: THwSnapshot);

{ Вносить профіль у знімок. Matches: чи підпис збігся з залізом цієї машини. }
procedure HwProfileApply(const Info: THwProfileInfo; const Source: string; Matches: Boolean;
  var Snap: THwSnapshot);

implementation

uses
  SysUtils, fpjson, jsonparser, vy_mcp_json;

function ObjStr(O: TJSONObject; const Key: string): string;
var
  D: TJSONData;
begin
  ObjStr := '';
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType = jtString) then
    ObjStr := D.AsString;
end;

function IsHex(const S: string; N: LongInt): Boolean;
var
  I: LongInt;
begin
  IsHex := Length(S) = N;
  if IsHex then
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
  SlugOk := (Slash > 1) and (Slash < Length(S)) and (Pos('/', Copy(S, Slash + 1, Length(S))) = 0);
  if not SlugOk then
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
  SlugOk := Prev <> '-';
end;

function StringList(O: TJSONObject; const Key: string; var Items: THwTextArray; MinCount: LongInt): string;
var
  D: TJSONData;
  A: TJSONArray;
  I: LongInt;
begin
  Items := nil;
  StringList := '';
  D := O.Find(Key);
  if (D = nil) or (D.JSONType <> jtArray) then
    Exit('немає масиву ' + Key);
  A := TJSONArray(D);
  if A.Count < MinCount then
    Exit(Key + ' порожній');
  SetLength(Items, A.Count);
  for I := 0 to A.Count - 1 do
  begin
    if (A.Items[I].JSONType <> jtString) or (Trim(A.Items[I].AsString) = '') then
      Exit(Key + ': елемент ' + IntToStr(I) + ' не є непорожнім рядком');
    Items[I] := A.Items[I].AsString;
  end;
end;

function SafeRelPath(const P: string): Boolean;
begin
  SafeRelPath := (P <> '') and (P[1] <> '/') and (P[1] <> '\') and (Pos('..', P) = 0) and (Pos(':', P) = 0);
end;

function HwProfileCheck(const Json: string; var Info: THwProfileInfo): string;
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
  if not JsonWellFormed(Json) then
    begin
      Data.Free;
      Exit('evidence.json не читається повністю');
    end;
  Data := GetJSON(Json);
    if (Data = nil) or (Data.JSONType <> jtObject) then
      begin
        Data.Free;
        Exit('evidence.json не є JSON-об''єктом');
      end;
    Root := TJSONObject(Data);

    P := ObjStr(Root, 'schema');
    if P <> 'wsm-profile-evidence/2' then
      begin
        P := ObjStr(Root, 'schema');
        Data.Free;
        Exit('непідтримувана схема доказів "' + P + '" (потрібна wsm-profile-evidence/2)');
      end;
    D := Root.Find('profile');
    if (D = nil) or (D.JSONType <> jtObject) then
      begin
        Data.Free;
        Exit('немає profile');
      end;
    Prof := TJSONObject(D);
    Info.Slug := ObjStr(Prof, 'slug');
    if not SlugOk(Info.Slug) then
      begin
        Data.Free;
        Exit('slug профілю не має вигляду vendor/model');
      end;
    if (ObjStr(Prof, 'vendor') = '') or (ObjStr(Prof, 'model') = '') then
      begin
        Data.Free;
        Exit('в profile немає vendor або model');
      end;
    Info.ReportId := ObjStr(Root, 'report_id');
    if Length(Info.ReportId) < 8 then
      begin
        Data.Free;
        Exit('немає report_id, на який посилаються докази');
      end;
    Info.VerifiedOn := ObjStr(Root, 'verified_on');
    if Info.VerifiedOn = '' then
      begin
        Data.Free;
        Exit('немає verified_on');
      end;

    D := Root.Find('verified_functions');
    if (D = nil) or (D.JSONType <> jtArray) or (TJSONArray(D).Count = 0) then
      begin
        Data.Free;
        Exit('немає verified_functions');
      end;
    A := TJSONArray(D);
    Info.PassCount := 0;
    for I := 0 to A.Count - 1 do
    begin
      if A.Items[I].JSONType <> jtObject then
        begin
          Data.Free;
          Exit('verified_functions: елемент ' + IntToStr(I) + ' не є об''єктом');
        end;
      Fn := TJSONObject(A.Items[I]);
      if ObjStr(Fn, 'name') = '' then
        begin
          Data.Free;
          Exit('verified_functions: функція без назви');
        end;
      P := ObjStr(Fn, 'status');
      if (P <> 'pass') and (P <> 'fail') and (P <> 'not-assessed') then
        begin
          Data.Free;
          Exit('verified_functions: статус "' + P + '" не з переліку');
        end;
      if P = 'pass' then
        Inc(Info.PassCount);
    end;
    if Info.PassCount = 0 then
      begin
        Data.Free;
        Exit('жодна функція не має статусу pass: це гіпотеза, не докази');
      end;

    P := StringList(Root, 'known_limitations', Info.KnownLimitations, 0);
    if P <> '' then
      begin
        Data.Free;
        Exit(P);
      end;
    P := StringList(Root, 'not_assessed', Info.NotAssessed, 1);
    if P <> '' then
      begin
        Data.Free;
        Exit(P);
      end;

    D := Root.Find('profile_source');
    if (D = nil) or (D.JSONType <> jtObject) or (TJSONObject(D).Find('path') = nil) or
       (ObjStr(TJSONObject(D), 'path') <> 'profile.scm') or not IsHex(ObjStr(TJSONObject(D), 'sha256'), 64) then
      begin
        Data.Free;
        Exit('немає profile_source з profile.scm і sha256');
      end;

    D := Root.Find('artifacts');
    if (D = nil) or (D.JSONType <> jtArray) then
      begin
        Data.Free;
        Exit('немає artifacts');
      end;
    A := TJSONArray(D);
    Seen := #10;
    for I := 0 to A.Count - 1 do
    begin
      if A.Items[I].JSONType <> jtObject then
        begin
          Data.Free;
          Exit('artifacts: елемент ' + IntToStr(I) + ' не є об''єктом');
        end;
      Art := TJSONObject(A.Items[I]);
      P := ObjStr(Art, 'path');
      if not SafeRelPath(P) then
        begin
          Data.Free;
          Exit('artifacts: небезпечний шлях "' + P + '"');
        end;
      if Pos(#10 + P + #10, Seen) > 0 then
        begin
          Data.Free;
          Exit('artifacts: шлях "' + P + '" повторюється');
        end;
      Seen := Seen + P + #10;
      if not IsHex(ObjStr(Art, 'sha256'), 64) then
        begin
          Data.Free;
          Exit('artifacts: у "' + P + '" немає коректного sha256');
        end;
    end;

    D := Root.Find('hardware_signature');
    if (D = nil) or (D.JSONType <> jtObject) then
      begin
        Data.Free;
        Exit('немає hardware_signature: профіль не можна зіставити із залізом автоматично');
      end;
    Sig := TJSONObject(D);
    P := StringList(Sig, 'pci_ids', Info.PciIds, 1);
    if P <> '' then
      begin
        Data.Free;
        Exit('hardware_signature: ' + P);
      end;
    for I := 0 to High(Info.PciIds) do
      if not ((Length(Info.PciIds[I]) = 9) and (Info.PciIds[I][5] = ':') and
              IsHex(Copy(Info.PciIds[I], 1, 4), 4) and IsHex(Copy(Info.PciIds[I], 6, 4), 4)) then
        begin
          Data.Free;
          Exit('hardware_signature: "' + Info.PciIds[I] + '" не має вигляду vvvv:dddd у нижньому регістрі');
        end;
    P := ObjStr(Sig, 'match');
    if (P <> '') and (P <> 'all') and (P <> 'any') then
      begin
        Data.Free;
        Exit('hardware_signature.match має бути all або any');
      end;
    Info.MatchAny := P = 'any';

    D := Root.Find('target_disk');
    if D <> nil then
    begin
      if D.JSONType <> jtObject then
        begin
          Data.Free;
          Exit('target_disk не є об''єктом');
        end;
      Info.DiskModel := Trim(ObjStr(TJSONObject(D), 'model'));
      D := TJSONObject(D).Find('size_bytes');
      if (Info.DiskModel = '') or (D = nil) or not (D.JSONType in [jtNumber]) or
         (TJSONNumber(D).NumberType <> ntInteger) and (TJSONNumber(D).NumberType <> ntInt64) or
         (D.AsInt64 < 1) then
        begin
          Data.Free;
          Exit('target_disk: потрібні model і додатне ціле size_bytes');
        end;
      Info.DiskSize := D.AsInt64;
      Info.HasTargetDisk := True;
    end;
    HwProfileCheck := '';
  Data.Free;
end;

function HwPciIdOf(const Modalias: string): string;
var
  V, D: string;
begin
  HwPciIdOf := '';
  { pci:vVVVVVVVVdDDDDDDDD...: 'v' на 5-й позиції, 8 цифр, 'd' на 14-й, 8 цифр }
  if (Copy(Modalias, 1, 4) <> 'pci:') or (Length(Modalias) < 22) or (Modalias[5] <> 'v') or
     (Modalias[14] <> 'd') then
    Exit;
  V := LowerCase(Copy(Modalias, 6, 8));
  D := LowerCase(Copy(Modalias, 15, 8));
  if IsHex(V, 8) and IsHex(D, 8) and (Copy(V, 1, 4) = '0000') and (Copy(D, 1, 4) = '0000') then
    HwPciIdOf := Copy(V, 5, 4) + ':' + Copy(D, 5, 4);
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
  HwProfileMatches := not Info.MatchAny;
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
  { Чесно про межі перевірки: сум артефактів тут не звірено. }
  N := Length(Snap.NotAssessed);
  SetLength(Snap.NotAssessed, N + 1);
  Snap.NotAssessed[N] := 'Контрольні суми артефактів профілю не звірено';
end;

end.
