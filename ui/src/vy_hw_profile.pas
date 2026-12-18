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

{$mode objfpc}{$H+}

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
    Exit(#$CE#$C5#$CD#$C1#$A4' '#$CD#$C1#$D3#$C9#$D7#$D5' ' + Key);
  A := TJSONArray(D);
  if A.Count < MinCount then
    Exit(Key + ' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA);
  SetLength(Items, A.Count);
  for I := 0 to A.Count - 1 do
  begin
    if (A.Items[I].JSONType <> jtString) or (Trim(A.Items[I].AsString) = '') then
      Exit(Key + ': '#$C5#$CC#$C5#$CD#$C5#$CE#$D4' ' + IntToStr(I) + ' '#$CE#$C5' '#$A4' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD' '#$D2#$D1#$C4#$CB#$CF#$CD);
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
        Exit('evidence.json '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$D7#$CE#$A6#$D3#$D4#$C0);
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
      Exit('evidence.json '#$CE#$C5' '#$A4' JSON-'#$CF#$C2''''''#$A4#$CB#$D4#$CF#$CD);
    Root := TJSONObject(Data);

    if ObjStr(Root, 'schema') <> 'wsm-profile-evidence/2' then
      Exit(#$CE#$C5#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$D7#$C1#$CE#$C1' '#$D3#$C8#$C5#$CD#$C1' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$22 + ObjStr(Root, 'schema') + #$22' ('#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$C1' wsm-profile-evidence/2)');
    D := Root.Find('profile');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit(#$CE#$C5#$CD#$C1#$A4' profile');
    Prof := TJSONObject(D);
    Info.Slug := ObjStr(Prof, 'slug');
    if not SlugOk(Info.Slug) then
      Exit('slug '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CE#$C5' '#$CD#$C1#$A4' '#$D7#$C9#$C7#$CC#$D1#$C4#$D5' vendor/model');
    if (ObjStr(Prof, 'vendor') = '') or (ObjStr(Prof, 'model') = '') then
      Exit(#$D7' profile '#$CE#$C5#$CD#$C1#$A4' vendor '#$C1#$C2#$CF' model');
    Info.ReportId := ObjStr(Root, 'report_id');
    if Length(Info.ReportId) < 8 then
      Exit(#$CE#$C5#$CD#$C1#$A4' report_id, '#$CE#$C1' '#$D1#$CB#$C9#$CA' '#$D0#$CF#$D3#$C9#$CC#$C1#$C0#$D4#$D8#$D3#$D1' '#$C4#$CF#$CB#$C1#$DA#$C9);
    Info.VerifiedOn := ObjStr(Root, 'verified_on');
    if Info.VerifiedOn = '' then
      Exit(#$CE#$C5#$CD#$C1#$A4' verified_on');

    D := Root.Find('verified_functions');
    if (D = nil) or (D.JSONType <> jtArray) or (TJSONArray(D).Count = 0) then
      Exit(#$CE#$C5#$CD#$C1#$A4' verified_functions');
    A := TJSONArray(D);
    Info.PassCount := 0;
    for I := 0 to A.Count - 1 do
    begin
      if A.Items[I].JSONType <> jtObject then
        Exit('verified_functions: '#$C5#$CC#$C5#$CD#$C5#$CE#$D4' ' + IntToStr(I) + ' '#$CE#$C5' '#$A4' '#$CF#$C2''''''#$A4#$CB#$D4#$CF#$CD);
      Fn := TJSONObject(A.Items[I]);
      if ObjStr(Fn, 'name') = '' then
        Exit('verified_functions: '#$C6#$D5#$CE#$CB#$C3#$A6#$D1' '#$C2#$C5#$DA' '#$CE#$C1#$DA#$D7#$C9);
      P := ObjStr(Fn, 'status');
      if (P <> 'pass') and (P <> 'fail') and (P <> 'not-assessed') then
        Exit('verified_functions: '#$D3#$D4#$C1#$D4#$D5#$D3' '#$22 + P + #$22' '#$CE#$C5' '#$DA' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$D5);
      if P = 'pass' then
        Inc(Info.PassCount);
    end;
    if Info.PassCount = 0 then
      Exit(#$D6#$CF#$C4#$CE#$C1' '#$C6#$D5#$CE#$CB#$C3#$A6#$D1' '#$CE#$C5' '#$CD#$C1#$A4' '#$D3#$D4#$C1#$D4#$D5#$D3#$D5' pass: '#$C3#$C5' '#$C7#$A6#$D0#$CF#$D4#$C5#$DA#$C1', '#$CE#$C5' '#$C4#$CF#$CB#$C1#$DA#$C9);

    P := StringList(Root, 'known_limitations', Info.KnownLimitations, 0);
    if P <> '' then
      Exit(P);
    P := StringList(Root, 'not_assessed', Info.NotAssessed, 1);
    if P <> '' then
      Exit(P);

    D := Root.Find('profile_source');
    if (D = nil) or (D.JSONType <> jtObject) or (TJSONObject(D).Find('path') = nil) or
       (ObjStr(TJSONObject(D), 'path') <> 'profile.scm') or not IsHex(ObjStr(TJSONObject(D), 'sha256'), 64) then
      Exit(#$CE#$C5#$CD#$C1#$A4' profile_source '#$DA' profile.scm '#$A6' sha256');

    D := Root.Find('artifacts');
    if (D = nil) or (D.JSONType <> jtArray) then
      Exit(#$CE#$C5#$CD#$C1#$A4' artifacts');
    A := TJSONArray(D);
    Seen := #10;
    for I := 0 to A.Count - 1 do
    begin
      if A.Items[I].JSONType <> jtObject then
        Exit('artifacts: '#$C5#$CC#$C5#$CD#$C5#$CE#$D4' ' + IntToStr(I) + ' '#$CE#$C5' '#$A4' '#$CF#$C2''''''#$A4#$CB#$D4#$CF#$CD);
      Art := TJSONObject(A.Items[I]);
      P := ObjStr(Art, 'path');
      if not SafeRelPath(P) then
        Exit('artifacts: '#$CE#$C5#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C9#$CA' '#$DB#$CC#$D1#$C8' '#$22 + P + #$22);
      if Pos(#10 + P + #10, Seen) > 0 then
        Exit('artifacts: '#$DB#$CC#$D1#$C8' '#$22 + P + #$22' '#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1);
      Seen := Seen + P + #10;
      if not IsHex(ObjStr(Art, 'sha256'), 64) then
        Exit('artifacts: '#$D5' '#$22 + P + #$22' '#$CE#$C5#$CD#$C1#$A4' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$CF#$C7#$CF' sha256');
    end;

    D := Root.Find('hardware_signature');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit(#$CE#$C5#$CD#$C1#$A4' hardware_signature: '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1' '#$DA#$A6#$D3#$D4#$C1#$D7#$C9#$D4#$C9' '#$A6#$DA' '#$DA#$C1#$CC#$A6#$DA#$CF#$CD' '#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$CF);
    Sig := TJSONObject(D);
    P := StringList(Sig, 'pci_ids', Info.PciIds, 1);
    if P <> '' then
      Exit('hardware_signature: ' + P);
    for I := 0 to High(Info.PciIds) do
      if not ((Length(Info.PciIds[I]) = 9) and (Info.PciIds[I][5] = ':') and
              IsHex(Copy(Info.PciIds[I], 1, 4), 4) and IsHex(Copy(Info.PciIds[I], 6, 4), 4)) then
        Exit('hardware_signature: '#$22 + Info.PciIds[I] + #$22' '#$CE#$C5' '#$CD#$C1#$A4' '#$D7#$C9#$C7#$CC#$D1#$C4#$D5' vvvv:dddd '#$D5' '#$CE#$C9#$D6#$CE#$D8#$CF#$CD#$D5' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$A6);
    P := ObjStr(Sig, 'match');
    if (P <> '') and (P <> 'all') and (P <> 'any') then
      Exit('hardware_signature.match '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' all '#$C1#$C2#$CF' any');
    Info.MatchAny := P = 'any';

    D := Root.Find('target_disk');
    if D <> nil then
    begin
      if D.JSONType <> jtObject then
        Exit('target_disk '#$CE#$C5' '#$A4' '#$CF#$C2''''''#$A4#$CB#$D4#$CF#$CD);
      Info.DiskModel := Trim(ObjStr(TJSONObject(D), 'model'));
      D := TJSONObject(D).Find('size_bytes');
      if (Info.DiskModel = '') or (D = nil) or not (D.JSONType in [jtNumber]) or
         (TJSONNumber(D).NumberType <> ntInteger) and (TJSONNumber(D).NumberType <> ntInt64) or
         (D.AsInt64 < 1) then
        Exit('target_disk: '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$A6' model '#$A6' '#$C4#$CF#$C4#$C1#$D4#$CE#$C5' '#$C3#$A6#$CC#$C5' size_bytes');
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
  Snap.NotAssessed[N] := #$EB#$CF#$CE#$D4#$D2#$CF#$CC#$D8#$CE#$A6' '#$D3#$D5#$CD#$C9' '#$C1#$D2#$D4#$C5#$C6#$C1#$CB#$D4#$A6#$D7' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CE#$C5' '#$DA#$D7#$A6#$D2#$C5#$CE#$CF;
end;

end.
