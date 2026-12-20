{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Перев╕рка Guix narinfo Signature проти ЯВНО переданого каталогу дов╕ри.

  Guix використову╓ ECDSA над кривою Ed25519 (це НЕ EdDSA/Ed25519).
  Перев╕рка й створення п╕дпису викону╓ться libgcrypt; приватний ключ
  чита╓ться лише для FPC publisher ╕ т╕льки з POSIX mode 0400/0600.

  Безпеков╕ меж╕:
  - ключ ╕з Signature S-expression сам по соб╕ н╕коли не ста╓ дов╕реним;
  - п╕дпис ма╓ зб╕гатися з одним ╕з *.pub у TrustedKeysDir;
  - п╕дпису╓ться точний масив байт╕в до рядка Signature:, включно з LF;
  - до Signature обов'язково мають бути р╕вно по одному StorePath, NarHash,
    References; transport metadata п╕сля Signature дозволен╕;
  - в╕дсутн╕й/пошкоджений п╕дпис або недоступна криптоб╕бл╕отека => в╕дмова;
  - keygen н╕коли не перезапису╓ ключ╕; приватний ключ створю╓ться mode 0400;
  - каталог дов╕ри ма╓ бути захищений власником системи в╕д запису звичайним
    користувачем. Шлях навмисно переда╓ться викликачем: системний trust path
    ще не ╓ затвердженим контрактом WSM.

  Зразок API:
    VerifyGuixNarInfoSignature(NarInfoBytes, '/etc/wsm/bazar/trusted-keys',
                               Signer, ErrorText)

  Файл ключа - звичайний Guix public-key S-expression (*.pub).
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
unit bazar_guix_signature;

interface


function VerifyGuixNarInfoSignature(
  const NarInfoText, TrustedKeysDir: RawByteString;
  out SignerKeyName, ErrorText: string
): Boolean;

{ Same verification, returning the SHA-256 of the exact trusted key bytes that
  libgcrypt actually used. Avoids reopening the key path after verification. }
function VerifyGuixNarInfoSignatureWithFingerprint(
  const NarInfoText, TrustedKeysDir: RawByteString;
  out SignerKeyName, SignerKeySha256, ErrorText: string
): Boolean;

{ Чистий рядок - лише ш╕стнадцятков╕ цифри, не порожн╕й. }
function IsHexText(const Value: RawByteString): Boolean;
{ Поле п╕дпису - недов╕рений метаданий рядок: без ';' ╕ керуючих байт╕в. }
function IsSafeSignatureLabel(const Value: RawByteString): Boolean;

{ Create a fresh Guix-compatible Ed25519-curve ECDSA key pair with exclusive,
  owner-only private-key creation. Existing paths are never overwritten. }
function GenerateGuixSigningKeyPair(
  const PrivateKeyPath, PublicKeyPath: RawByteString;
  out ErrorText: string
): Boolean;

{ Sign the signed prefix of an unsigned narinfo body, then insert Signature:
  immediately after References and before transport metadata. The private key
  must be a regular owner-controlled file with no group/other permissions. }
function SignGuixNarInfo(
  const NarInfoBody, PrivateKeyPath, KeyLabel: RawByteString;
  out SignedNarInfo: RawByteString;
  out ErrorText: string
): Boolean;

implementation

uses
  Classes, SysUtils, DynLibs, bazar_sha256, bazar_nar
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF};

{ FPC 3.2.2 не ма╓ fpFsync у BaseUnix, а 3.3.1 ма╓. Щоб юн╕т збирався
  обома, кличе posix fsync напряму - в╕н ╓ в glibc ╕ в musl. }
function Fsync(FD: LongInt): LongInt; cdecl; external 'c' name 'fsync';

type
  TGcryCheckVersion = function(ReqVersion: PChar): PChar; cdecl;
  TGcrySexpNew = function(RetSexp: PPointer; Buffer: Pointer;
    Buflen: SizeUInt; Autodetect: LongInt): LongWord; cdecl;
  TGcryPkVerify = function(Sig, Data, PKey: Pointer): LongWord; cdecl;
  TGcrySexpRelease = procedure(Sexp: Pointer); cdecl;
  TGcryPkSign = function(RetSig: PPointer; Data, SKey: Pointer): LongWord; cdecl;
  TGcryPkGenkey = function(RetKey: PPointer; Params: Pointer): LongWord; cdecl;
  TGcrySexpFindToken = function(List: Pointer; Token: PChar;
    TokenLength: SizeUInt): Pointer; cdecl;
  TGcrySexpSprint = function(Sexp: Pointer; Format: LongInt;
    Buffer: PChar; BufferLength: SizeUInt): SizeUInt; cdecl;

function CountOccurrences(const Text, Needle: RawByteString): Integer;
var
  I, LastStart: SizeInt;
begin
  Result := 0;
  if (Text = '') or (Needle = '') or (Length(Needle) > Length(Text)) then
    Exit;
  { Linear scan: metadata is untrusted and capped at 1 MiB; avoid repeated
    tail copies that turn an adversarial repeated marker into quadratic work. }
  LastStart := Length(Text) - Length(Needle) + 1;
  for I := 1 to LastStart do
    if CompareMem(@Text[I], @Needle[1], Length(Needle)) then
      Inc(Result);
end;

function IsHexText(const Value: RawByteString): Boolean;
var
  I: SizeInt;
begin
  Result := Value <> '';
  for I := 1 to Length(Value) do
    if not (Value[I] in ['0'..'9', 'a'..'f', 'A'..'F']) then
      Exit(False);
end;

function IsSafeSignatureLabel(const Value: RawByteString): Boolean;
var
  I: SizeInt;
begin
  { The field is untrusted metadata, not an identity. Permit ordinary UTF-8
    labels but reject separators and control bytes that break field parsing. }
  Result := Value <> '';
  for I := 1 to Length(Value) do
    if (Value[I] = ';') or (Ord(Value[I]) < 33) or (Ord(Value[I]) = 127) then
      Exit(False);
end;

function HexField(const SexpText, Marker: RawByteString;
  out HexValue: RawByteString): Boolean;
var
  P, Q: SizeInt;
  Tail: RawByteString;
begin
  HexValue := '';
  Result := False;
  if CountOccurrences(SexpText, Marker) <> 1 then
    Exit;
  P := Pos(Marker, SexpText);
  Inc(P, Length(Marker));
  Tail := Copy(SexpText, P, Length(SexpText) - P + 1);
  Q := Pos('#)', Tail);
  if Q <= 1 then
    Exit;
  HexValue := Copy(Tail, 1, Q - 1);
  Result := (Length(HexValue) = 64) and IsHexText(HexValue);
end;

function DecodeBase64(const Encoded: RawByteString;
  out Decoded: RawByteString): Boolean;
var
  I, OutAt, V0, V1, V2, V3: SizeInt;
  C0, C1, C2, C3: AnsiChar;

  function ValueOf(C: AnsiChar): Integer;
  begin
    case C of
      'A'..'Z': Result := Ord(C) - Ord('A');
      'a'..'z': Result := Ord(C) - Ord('a') + 26;
      '0'..'9': Result := Ord(C) - Ord('0') + 52;
      '+': Result := 62;
      '/': Result := 63;
    else
      Result := -1;
    end;
  end;

begin
  Decoded := '';
  Result := False;
  if (Encoded = '') or ((Length(Encoded) mod 4) <> 0) then
    Exit;
  SetLength(Decoded, (Length(Encoded) div 4) * 3);
  OutAt := 1;
  I := 1;
  while I <= Length(Encoded) do
  begin
    C0 := Encoded[I];
    C1 := Encoded[I + 1];
    C2 := Encoded[I + 2];
    C3 := Encoded[I + 3];
    V0 := ValueOf(C0);
    V1 := ValueOf(C1);
    if (V0 < 0) or (V1 < 0) then
      Exit;
    if C2 = '=' then
    begin
      if (C3 <> '=') or (I + 3 <> Length(Encoded)) or
         ((V1 and $0F) <> 0) then
        Exit;
      Decoded[OutAt] := AnsiChar((V0 shl 2) or (V1 shr 4));
      Inc(OutAt);
    end
    else
    begin
      V2 := ValueOf(C2);
      if V2 < 0 then
        Exit;
      Decoded[OutAt] := AnsiChar((V0 shl 2) or (V1 shr 4));
      Inc(OutAt);
      if C3 = '=' then
      begin
        if (I + 3 <> Length(Encoded)) or ((V2 and $03) <> 0) then
          Exit;
        Decoded[OutAt] := AnsiChar(((V1 and $0F) shl 4) or (V2 shr 2));
        Inc(OutAt);
      end
      else
      begin
        V3 := ValueOf(C3);
        if V3 < 0 then
          Exit;
        Decoded[OutAt] := AnsiChar(((V1 and $0F) shl 4) or (V2 shr 2));
        Inc(OutAt);
        Decoded[OutAt] := AnsiChar(((V2 and $03) shl 6) or V3);
        Inc(OutAt);
      end;
    end;
    Inc(I, 4);
  end;
  SetLength(Decoded, OutAt - 1);
  Result := True;
end;

function HasRequiredSignedFields(const SignedBody: RawByteString;
  out ErrorText: string): Boolean;
var
  StartAt, LineEnd, Colon: SizeInt;
  Line, Key, Value: RawByteString;
  StorePathCount, NarHashCount, ReferencesCount: Integer;
begin
  Result := False;
  ErrorText := '';
  StorePathCount := 0;
  NarHashCount := 0;
  ReferencesCount := 0;
  StartAt := 1;

  while StartAt <= Length(SignedBody) do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(SignedBody)) and (SignedBody[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(SignedBody, StartAt, LineEnd - StartAt);
    if (Line <> '') and (Line[Length(Line)] = #13) then
      Delete(Line, Length(Line), 1);

    if Line <> '' then
    begin
      Colon := Pos(':', Line);
      if Colon > 0 then
      begin
        Key := Copy(Line, 1, Colon - 1);
        Value := Copy(Line, Colon + 1, Length(Line) - Colon);

        if Key = 'StorePath' then
        begin
          Inc(StorePathCount);
          if (Value = '') or (Value[1] <> ' ') or
             (Length(Value) = 1) then
          begin
            ErrorText := 'п╕дписаний StorePath ма╓ м╕стити непорожн╓ значення';
            Exit;
          end;
        end
        else if Key = 'NarHash' then
        begin
          Inc(NarHashCount);
          if (Value = '') or (Value[1] <> ' ') or
             (Length(Value) = 1) then
          begin
            ErrorText := 'п╕дписаний NarHash ма╓ м╕стити непорожн╓ значення';
            Exit;
          end;
        end
        else if Key = 'References' then
        begin
          Inc(ReferencesCount);
          if (Value = '') or (Value[1] <> ' ') then
          begin
            ErrorText := 'п╕дписаний References ма╓ мати формат поля narinfo';
            Exit;
          end;
        end;
      end;
    end;

    if LineEnd > Length(SignedBody) then
      Break;
    StartAt := LineEnd + 1;
  end;

  if StorePathCount <> 1 then
  begin
    ErrorText := 'перед Signature ма╓ бути р╕вно одне поле StorePath';
    Exit;
  end;
  if NarHashCount <> 1 then
  begin
    ErrorText := 'перед Signature ма╓ бути р╕вно одне поле NarHash';
    Exit;
  end;
  if ReferencesCount <> 1 then
  begin
    ErrorText := 'перед Signature ма╓ бути р╕вно одне поле References';
    Exit;
  end;
  Result := True;
end;

function SplitNarInfoSignature(const NarInfo: RawByteString;
  out SignedBody, SignatureValue: RawByteString;
  out ErrorText: string): Boolean;
var
  I, LineStart, LineEnd: SizeInt;
  Line: RawByteString;
begin
  Result := False;
  SignedBody := '';
  SignatureValue := '';
  ErrorText := '';

  if CountOccurrences(NarInfo, 'Signature:') <> 1 then
  begin
    ErrorText := 'narinfo ма╓ м╕стити р╕вно одне поле Signature';
    Exit;
  end;

  LineStart := 0;
  for I := 1 to Length(NarInfo) - Length('Signature:') + 1 do
    if (Copy(NarInfo, I, Length('Signature:')) = 'Signature:') and
       ((I = 1) or (NarInfo[I - 1] = #10)) then
    begin
      LineStart := I;
      Break;
    end;
  if LineStart = 0 then
  begin
    ErrorText := 'Signature не почина╓ться з нового рядка';
    Exit;
  end;

  { Guix allows unsigned transport fields after Signature. The signed payload is
    exactly the byte prefix ending immediately before the Signature line. }
  LineEnd := Length(NarInfo) + 1;
  for I := LineStart to Length(NarInfo) do
    if NarInfo[I] in [#10, #13] then
    begin
      LineEnd := I;
      Break;
    end;

  Line := Copy(NarInfo, LineStart, LineEnd - LineStart);
  if Copy(Line, 1, Length('Signature: ')) <> 'Signature: ' then
  begin
    ErrorText := 'неправильний формат рядка Signature';
    Exit;
  end;

  SignedBody := Copy(NarInfo, 1, LineStart - 1);
  if (SignedBody = '') or (SignedBody[Length(SignedBody)] <> #10) then
  begin
    ErrorText := 'п╕дписаний блок narinfo ма╓ завершуватися LF';
    Exit;
  end;
  if not HasRequiredSignedFields(SignedBody, ErrorText) then
    Exit;

  SignatureValue := Copy(Line, Length('Signature: ') + 1,
    Length(Line) - Length('Signature: '));
  if SignatureValue = '' then
  begin
    ErrorText := 'порожн╓ поле Signature';
    Exit;
  end;
  Result := True;
end;

function SplitSignatureValue(const Value: RawByteString;
  out KeyLabel, EncodedSexp: RawByteString): Boolean;
var
  P1, P2: SizeInt;
begin
  Result := False;
  KeyLabel := '';
  EncodedSexp := '';
  P1 := Pos(';', Value);
  if P1 <= 1 then
    Exit;
  P2 := Pos(';', Copy(Value, P1 + 1, Length(Value) - P1));
  if P2 = 0 then
    Exit;
  Inc(P2, P1);
  if Copy(Value, 1, P1 - 1) <> '1' then
    Exit;
  KeyLabel := Copy(Value, P1 + 1, P2 - P1 - 1);
  EncodedSexp := Copy(Value, P2 + 1, Length(Value) - P2);
  Result := IsSafeSignatureLabel(KeyLabel) and (EncodedSexp <> '');
end;

function IsAsciiSexp(const Text: RawByteString): Boolean;
var
  I: SizeInt;
begin
  Result := Text <> '';
  for I := 1 to Length(Text) do
    if (Ord(Text[I]) > 126) or
       ((Ord(Text[I]) < 32) and not (Text[I] in [#9, #10, #13])) then
      Exit(False);
end;

function ValidateSignatureSexp(const SexpText: RawByteString;
  out EmbeddedKeyQ, DigestHex: RawByteString;
  out ErrorText: string): Boolean;
var
  RHex, SHex: RawByteString;
begin
  Result := False;
  EmbeddedKeyQ := '';
  DigestHex := '';
  ErrorText := '';

  if not IsAsciiSexp(SexpText) then
  begin
    ErrorText := 'Signature S-expression м╕стить не-ASCII байти';
    Exit;
  end;

  if (CountOccurrences(SexpText, '(signature') <> 1) or
     (CountOccurrences(SexpText, '(data') <> 1) or
     (CountOccurrences(SexpText, '(flags rfc6979)') <> 1) or
     (CountOccurrences(SexpText, '(hash sha256 #') <> 1) or
     (CountOccurrences(SexpText, '(sig-val') <> 1) or
     (CountOccurrences(SexpText, '(ecdsa') <> 1) or
     (CountOccurrences(SexpText, '(public-key') <> 1) or
     (CountOccurrences(SexpText, '(curve Ed25519)') <> 1) then
  begin
    ErrorText := 'неп╕дтримувана або неоднозначна Guix Signature S-expression';
    Exit;
  end;

  if not HexField(SexpText, '(hash sha256 #', DigestHex) or
     not HexField(SexpText, '(r #', RHex) or
     not HexField(SexpText, '(s #', SHex) or
     not HexField(SexpText, '(q #', EmbeddedKeyQ) then
  begin
    ErrorText := 'Signature ма╓ некоректн╕ SHA-256, r, s або q';
    Exit;
  end;

  Result := True;
end;

function TrustedPathIsSafe(const Path: string; ExpectDirectory: Boolean;
  out ErrorText: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
{$ENDIF}
begin
  Result := False;
  ErrorText := '';
  if ExpectDirectory then
  begin
    if IsLink(Path) or not DirectoryExists(Path) then
    begin
      ErrorText := 'каталог дов╕ри не знайдено або це symlink: ' + Path;
      Exit;
    end;
  end
  else if not IsRegularFile(Path) then
  begin
    ErrorText := 'дов╕рений ключ ма╓ бути звичайним файлом без symlink або special node: ' + Path;
    Exit;
  end;

{$IFDEF UNIX}
  if fpLStat(Path, St) <> 0 then
  begin
    ErrorText := 'не вдалося перев╕рити власника та права дов╕реного шляху: ' + Path;
    Exit;
  end;
  if (St.st_uid <> 0) and (St.st_uid <> fpGetEuid) then
  begin
    ErrorText := 'дов╕рений шлях ма╓ належати root або поточному користувачу: ' + Path;
    Exit;
  end;
  { POSIX 0022: group-write or other-write. Owner write is allowed, but
    neither a shared group nor an unrelated user may replace trusted keys. }
  if (St.st_mode and &0022) <> 0 then
  begin
    ErrorText := 'дов╕рений шлях не може бути доступним на запис груп╕ чи вс╕м: ' + Path;
    Exit;
  end;
{$ENDIF}
  Result := True;
end;

function ReadSmallTextFile(const Path: string;
  out Text: RawByteString; out ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  Text := '';
  ErrorText := '';
  if not TrustedPathIsSafe(Path, False, ErrorText) then
    Exit;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      if (F.Size <= 0) or (F.Size > 65536) then
      begin
        ErrorText := 'розм╕р public key ма╓ бути в межах 1..65536 байт╕в';
        Exit;
      end;
      SetLength(Text, F.Size);
      F.ReadBuffer(Text[1], Length(Text));
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      ErrorText := 'не вдалося прочитати public key: ' + E.Message;
      Exit;
    end;
  end;
  Result := True;
end;

function ValidateTrustedPublicKey(const KeyText: RawByteString;
  out KeyQ: RawByteString; out ErrorText: string): Boolean;
begin
  Result := False;
  KeyQ := '';
  ErrorText := '';
  if not IsAsciiSexp(KeyText) or
     (CountOccurrences(KeyText, '(public-key') <> 1) or
     (CountOccurrences(KeyText, '(curve Ed25519)') <> 1) or
     (CountOccurrences(KeyText, '(d #') <> 0) or
     (CountOccurrences(KeyText, '(private-key') <> 0) then
  begin
    ErrorText := 'дов╕рений файл ма╓ бути лише Guix public-key для Ed25519 curve';
    Exit;
  end;
  if not HexField(KeyText, '(q #', KeyQ) then
  begin
    ErrorText := 'у дов╕реному public key некоректне поле q';
    Exit;
  end;
  Result := True;
end;

function OpenGcrypt(out Lib: TLibHandle;
  out CheckVersionFn: TGcryCheckVersion;
  out SexpNewFn: TGcrySexpNew;
  out PkVerifyFn: TGcryPkVerify;
  out SexpReleaseFn: TGcrySexpRelease;
  out ErrorText: string): Boolean;
begin
  Result := False;
  Lib := 0;
  CheckVersionFn := nil;
  SexpNewFn := nil;
  PkVerifyFn := nil;
  SexpReleaseFn := nil;
  ErrorText := '';

  {$IFDEF WSM_WASI}
  ErrorText := 'перев╕рка Guix Signature недоступна в WASI: libgcrypt не п╕дключено';
  Exit;
  {$ELSE}
    {$IFDEF WINDOWS}
    Lib := LoadLibrary('libgcrypt-20.dll');
    if Lib = 0 then
      Lib := LoadLibrary('libgcrypt.dll');
    {$ELSE}
      {$IFDEF DARWIN}
      Lib := LoadLibrary('libgcrypt.20.dylib');
      if Lib = 0 then
        Lib := LoadLibrary('libgcrypt.dylib');
      {$ELSE}
      Lib := LoadLibrary('libgcrypt.so.20');
      if Lib = 0 then
        Lib := LoadLibrary('libgcrypt.so');
      {$ENDIF}
    {$ENDIF}
  {$ENDIF}

  if Lib = 0 then
  begin
    ErrorText := 'libgcrypt не знайдено; п╕дпис не можна перев╕рити';
    Exit;
  end;

  CheckVersionFn := TGcryCheckVersion(GetProcedureAddress(Lib, 'gcry_check_version'));
  SexpNewFn := TGcrySexpNew(GetProcedureAddress(Lib, 'gcry_sexp_new'));
  PkVerifyFn := TGcryPkVerify(GetProcedureAddress(Lib, 'gcry_pk_verify'));
  SexpReleaseFn := TGcrySexpRelease(GetProcedureAddress(Lib, 'gcry_sexp_release'));
  if (not Assigned(CheckVersionFn)) or (not Assigned(SexpNewFn)) or
     (not Assigned(PkVerifyFn)) or (not Assigned(SexpReleaseFn)) then
  begin
    UnloadLibrary(Lib);
    Lib := 0;
    ErrorText := 'libgcrypt не ма╓ потр╕бного набору функц╕й';
    Exit;
  end;
  if CheckVersionFn(nil) = nil then
  begin
    UnloadLibrary(Lib);
    Lib := 0;
    ErrorText := 'libgcrypt не пройшов перев╕рку сум╕сност╕';
    Exit;
  end;
  Result := True;
end;

function NewSexp(const Text: RawByteString; NewFn: TGcrySexpNew;
  out Sexp: Pointer): Boolean;
begin
  Sexp := nil;
  Result := (Text <> '') and
    (NewFn(@Sexp, Pointer(PChar(Text)), SizeUInt(Length(Text)), 1) = 0) and
    (Sexp <> nil);
end;

function OpenGcryptSigner(out Lib: TLibHandle;
  out CheckVersionFn: TGcryCheckVersion;
  out SexpNewFn: TGcrySexpNew;
  out PkVerifyFn: TGcryPkVerify;
  out SexpReleaseFn: TGcrySexpRelease;
  out PkSignFn: TGcryPkSign;
  out PkGenkeyFn: TGcryPkGenkey;
  out SexpFindTokenFn: TGcrySexpFindToken;
  out SexpSprintFn: TGcrySexpSprint;
  out ErrorText: string): Boolean;
begin
  Result := False;
  PkSignFn := nil;
  PkGenkeyFn := nil;
  SexpFindTokenFn := nil;
  SexpSprintFn := nil;
  if not OpenGcrypt(Lib, CheckVersionFn, SexpNewFn, PkVerifyFn,
    SexpReleaseFn, ErrorText) then
    Exit;

  PkSignFn := TGcryPkSign(GetProcedureAddress(Lib, 'gcry_pk_sign'));
  PkGenkeyFn := TGcryPkGenkey(GetProcedureAddress(Lib, 'gcry_pk_genkey'));
  SexpFindTokenFn := TGcrySexpFindToken(
    GetProcedureAddress(Lib, 'gcry_sexp_find_token'));
  SexpSprintFn := TGcrySexpSprint(
    GetProcedureAddress(Lib, 'gcry_sexp_sprint'));

  if (not Assigned(PkSignFn)) or (not Assigned(PkGenkeyFn)) or
     (not Assigned(SexpFindTokenFn)) or (not Assigned(SexpSprintFn)) then
  begin
    UnloadLibrary(Lib);
    Lib := 0;
    ErrorText := 'libgcrypt не ма╓ функц╕й Guix keygen/sign/S-expression export';
    Exit;
  end;
  Result := True;
end;

function SexpToText(Sexp: Pointer; SprintFn: TGcrySexpSprint;
  out Text: RawByteString; out ErrorText: string): Boolean;
var
  Needed, Written: SizeUInt;
begin
  Result := False;
  Text := '';
  ErrorText := '';
  if Sexp = nil then
  begin
    ErrorText := 'порожн╕й S-expression для експорту';
    Exit;
  end;
  Needed := SprintFn(Sexp, 3, nil, 0); { GCRYSEXP_FMT_ADVANCED }
  if (Needed = 0) or (Needed > 65536) then
  begin
    ErrorText := 'libgcrypt повернув некоректний розм╕р S-expression';
    Exit;
  end;
  SetLength(Text, Needed);
  Written := SprintFn(Sexp, 3, PChar(Text), Needed);
  if (Written = 0) or (Written > Needed) then
  begin
    Text := '';
    ErrorText := 'libgcrypt не зм╕г сер╕ал╕зувати S-expression';
    Exit;
  end;
  if (Length(Text) > 0) and (Text[Length(Text)] = #0) then
    SetLength(Text, Length(Text) - 1);
  if Text = '' then
  begin
    ErrorText := 'libgcrypt експортував порожн╕й S-expression';
    Exit;
  end;
  Result := True;
end;

function ReadPrivateKeyFile(const Path: string;
  out KeyText: RawByteString; out ErrorText: string): Boolean;
{$IFDEF UNIX}
var
  FD, CountRead: LongInt;
  St: Stat;
  Offset: SizeInt;
{$ENDIF}
begin
  Result := False;
  KeyText := '';
  ErrorText := '';
{$IFDEF UNIX}
  { Open first, then inspect the same descriptor: lstat(path)+open(path) would
    permit a symlink replacement between the check and the read. }
  FD := fpOpen(PChar(Path), O_RDONLY or O_NOFOLLOW or O_NONBLOCK);
  if FD < 0 then
  begin
    ErrorText := 'не вдалося безпечно в╕дкрити приватний ключ без symlink';
    Exit;
  end;
  try
    if fpFStat(FD, St) <> 0 then
    begin
      ErrorText := 'не вдалося перев╕рити в╕дкритий приватний ключ';
      Exit;
    end;
    if not fpS_ISREG(St.st_mode) then
    begin
      ErrorText := 'приватний ключ ма╓ бути звичайним файлом';
      Exit;
    end;
    if (St.st_uid <> 0) and (St.st_uid <> fpGetEuid) then
    begin
      ErrorText := 'приватний ключ ма╓ належати root або поточному користувачу';
      Exit;
    end;
    if (St.st_mode and &0077) <> 0 then
    begin
      ErrorText := 'приватний ключ не може мати права для групи чи ╕нших користувач╕в';
      Exit;
    end;
    if (St.st_size <= 0) or (St.st_size > 65536) then
    begin
      ErrorText := 'розм╕р приватного ключа ма╓ бути в межах 1..65536 байт╕в';
      Exit;
    end;
    SetLength(KeyText, St.st_size);
    Offset := 0;
    while Offset < Length(KeyText) do
    begin
      CountRead := fpRead(FD, KeyText[Offset + 1], Length(KeyText) - Offset);
      if CountRead <= 0 then
      begin
        KeyText := '';
        ErrorText := 'не вдалося повн╕стю прочитати приватний ключ';
        Exit;
      end;
      Inc(Offset, CountRead);
    end;
  finally
    fpClose(FD);
  end;
{$ELSE}
  ErrorText := 'читання приватного signing key п╕дтриму╓ться лише на POSIX';
  Exit;
{$ENDIF}
  Result := True;
end;

function ValidatePrivateKey(const KeyText: RawByteString;
  out KeyQ: RawByteString; out ErrorText: string): Boolean;
var
  SecretD: RawByteString;
begin
  Result := False;
  KeyQ := '';
  SecretD := '';
  ErrorText := '';
  if not IsAsciiSexp(KeyText) or
     (CountOccurrences(KeyText, '(private-key') <> 1) or
     (CountOccurrences(KeyText, '(public-key') <> 0) or
     (CountOccurrences(KeyText, '(curve Ed25519)') <> 1) or
     (CountOccurrences(KeyText, '(q #') <> 1) or
     (CountOccurrences(KeyText, '(d #') <> 1) then
  begin
    ErrorText := 'файл ма╓ бути Guix private-key S-expression для Ed25519 curve';
    Exit;
  end;
  if not HexField(KeyText, '(q #', KeyQ) or
     not HexField(KeyText, '(d #', SecretD) then
  begin
    ErrorText := 'приватний ключ ма╓ некоректн╕ 32-байтов╕ q або d';
    Exit;
  end;
  Result := True;
end;

function WriteExclusiveFile(const Path: RawByteString; const Data: RawByteString;
  CreateMode, FinalMode: Cardinal; out ErrorText: string): Boolean;
{$IFDEF UNIX}
var
  FD, Written: LongInt;
  Offset: SizeInt;
  ParentPath: string;
  ParentSt: Stat;
{$ENDIF}
begin
  Result := False;
  ErrorText := '';
{$IFDEF UNIX}
  ParentPath := ExtractFileDir(ExpandFileName(string(Path)));
  if (ParentPath = '') or (fpLStat(PChar(ParentPath), ParentSt) <> 0) or
     (not fpS_ISDIR(ParentSt.st_mode)) or
     ((ParentSt.st_uid <> 0) and (ParentSt.st_uid <> fpGetEuid)) or
     ((ParentSt.st_mode and &0022) <> 0) then
  begin
    ErrorText := 'каталог signing key ма╓ бути звичайним, контрольованим root/користувачем ╕ не сп╕льним на запис';
    Exit;
  end;
  FD := fpOpen(PChar(Path), O_WRONLY or O_CREAT or O_EXCL, CreateMode);
  if FD < 0 then
  begin
    ErrorText := 'файл уже ╕сну╓ або не вдалося створити його ексклюзивно: ' +
      string(Path);
    Exit;
  end;
  try
    Offset := 0;
    while Offset < Length(Data) do
    begin
      Written := fpWrite(FD, @Data[Offset + 1], Length(Data) - Offset);
      if Written <= 0 then
        raise Exception.Create('помилка запису ключового файла');
      Inc(Offset, Written);
    end;
    if Fsync(FD) <> 0 then
      raise Exception.Create('не вдалося синхрон╕зувати ключовий файл');
    if fpClose(FD) <> 0 then
      raise Exception.Create('не вдалося закрити ключовий файл');
    FD := -1;
    { Path-based chmod is safe because the parent directory was lstat-checked
      and is not writable by group/others; O_EXCL created the final node. }
    if fpChmod(PChar(Path), FinalMode) <> 0 then
      raise Exception.Create('не вдалося встановити безпечн╕ права ключового файла');
    Result := True;
  except
    on E: Exception do
      ErrorText := E.Message;
  end;
  if FD >= 0 then
    fpClose(FD);
  if not Result then
    fpUnlink(PChar(Path));
{$ELSE}
  ErrorText := 'створення Guix signing key п╕дтриму╓ться лише на POSIX';
{$ENDIF}
end;

function CountFieldLines(const Text, FieldName: RawByteString): Integer;
var
  StartAt, LineEnd: SizeInt;
  Line: RawByteString;
begin
  Result := 0;
  StartAt := 1;
  while StartAt <= Length(Text) do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(Text)) and (Text[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(Text, StartAt, LineEnd - StartAt);
    if Copy(Line, 1, Length(FieldName) + 1) = FieldName + ':' then
      Inc(Result);
    if LineEnd > Length(Text) then
      Break;
    StartAt := LineEnd + 1;
  end;
end;

function SplitUnsignedNarInfo(const NarInfoBody: RawByteString;
  out SignedBody, TransportTail: RawByteString;
  out ErrorText: string): Boolean;
var
  StartAt, LineEnd, RefEnd: SizeInt;
  Line: RawByteString;
begin
  Result := False;
  SignedBody := '';
  TransportTail := '';
  ErrorText := '';
  if (Length(NarInfoBody) = 0) or (Length(NarInfoBody) > 1024 * 1024) then
  begin
    ErrorText := 'narinfo ма╓ бути в межах 1..1048576 байт╕в';
    Exit;
  end;
  if Pos(#13, NarInfoBody) <> 0 then
  begin
    ErrorText := 'narinfo перед п╕дписом ма╓ використовувати канон╕чн╕ LF';
    Exit;
  end;
  if CountOccurrences(NarInfoBody, 'Signature:') <> 0 then
  begin
    ErrorText := 'SignGuixNarInfo прийма╓ лише narinfo без Signature';
    Exit;
  end;
  if CountFieldLines(NarInfoBody, 'References') <> 1 then
  begin
    ErrorText := 'narinfo ма╓ м╕стити р╕вно одне поле References';
    Exit;
  end;

  RefEnd := 0;
  StartAt := 1;
  while StartAt <= Length(NarInfoBody) do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(NarInfoBody)) and (NarInfoBody[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(NarInfoBody, StartAt, LineEnd - StartAt);
    if Copy(Line, 1, Length('References:')) = 'References:' then
    begin
      if LineEnd > Length(NarInfoBody) then
      begin
        ErrorText := 'рядок References ма╓ завершуватися LF';
        Exit;
      end;
      RefEnd := LineEnd;
      Break;
    end;
    if LineEnd > Length(NarInfoBody) then
      Break;
    StartAt := LineEnd + 1;
  end;

  if RefEnd = 0 then
  begin
    ErrorText := 'не знайдено рядок References';
    Exit;
  end;
  SignedBody := Copy(NarInfoBody, 1, RefEnd);
  TransportTail := Copy(NarInfoBody, RefEnd + 1, Length(NarInfoBody) - RefEnd);

  if not HasRequiredSignedFields(SignedBody, ErrorText) then
    Exit;
  if (CountFieldLines(TransportTail, 'URL') <> 1) or
     (CountFieldLines(TransportTail, 'Compression') <> 1) or
     (CountFieldLines(TransportTail, 'FileHash') <> 1) or
     (CountFieldLines(TransportTail, 'FileSize') <> 1) then
  begin
    ErrorText := 'п╕сля References потр╕бн╕ р╕вно по одному URL, Compression, FileHash ╕ FileSize';
    Exit;
  end;
  Result := True;
end;

function HexFieldPadded64(const SexpText, Marker: RawByteString;
  out HexValue: RawByteString): Boolean;
var
  P, Q: SizeInt;
  Tail: RawByteString;
begin
  Result := False;
  HexValue := '';
  if CountOccurrences(SexpText, Marker) <> 1 then
    Exit;
  P := Pos(Marker, SexpText);
  Inc(P, Length(Marker));
  Tail := Copy(SexpText, P, Length(SexpText) - P + 1);
  Q := Pos('#)', Tail);
  if Q <= 1 then
    Exit;
  HexValue := Copy(Tail, 1, Q - 1);
  if (Length(HexValue) = 0) or (Length(HexValue) > 64) or
     not IsHexText(HexValue) then
  begin
    HexValue := '';
    Exit;
  end;
  while Length(HexValue) < 64 do
    HexValue := '0' + HexValue;
  HexValue := UpperCase(HexValue);
  Result := True;
end;

function Base64Encode(const Data: RawByteString): RawByteString;
const
  Alphabet: RawByteString =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  I, N, A, B, C: SizeInt;
begin
  Result := '';
  I := 1;
  while I <= Length(Data) do
  begin
    N := Length(Data) - I + 1;
    A := Ord(Data[I]);
    B := 0;
    C := 0;
    if N > 1 then
      B := Ord(Data[I + 1]);
    if N > 2 then
      C := Ord(Data[I + 2]);

    Result := Result + Alphabet[(A shr 2) + 1] +
      Alphabet[(((A and 3) shl 4) or (B shr 4)) + 1];
    if N > 1 then
      Result := Result + Alphabet[(((B and 15) shl 2) or (C shr 6)) + 1]
    else
      Result := Result + '=';
    if N > 2 then
      Result := Result + Alphabet[(C and 63) + 1]
    else
      Result := Result + '=';
    Inc(I, 3);
  end;
end;

function VerifyWithTrustedKey(const SignatureSexp, DataSexp,
  PublicKeyText: RawByteString; SexpNewFn: TGcrySexpNew;
  PkVerifyFn: TGcryPkVerify; SexpReleaseFn: TGcrySexpRelease;
  out ErrorText: string): Boolean;
var
  Sig, Data, Key: Pointer;
begin
  Result := False;
  ErrorText := '';
  Sig := nil;
  Data := nil;
  Key := nil;
  try
    if not NewSexp(SignatureSexp, SexpNewFn, Sig) then
    begin
      ErrorText := 'libgcrypt в╕дхилив Signature S-expression';
      Exit;
    end;
    if not NewSexp(DataSexp, SexpNewFn, Data) then
    begin
      ErrorText := 'libgcrypt в╕дхилив data S-expression';
      Exit;
    end;
    if not NewSexp(PublicKeyText, SexpNewFn, Key) then
    begin
      ErrorText := 'libgcrypt в╕дхилив дов╕рений public key';
      Exit;
    end;
    if PkVerifyFn(Sig, Data, Key) <> 0 then
    begin
      ErrorText := 'libgcrypt: п╕дпис не в╕дпов╕да╓ дов╕реному ключу';
      Exit;
    end;
    Result := True;
  finally
    if Sig <> nil then
      SexpReleaseFn(Sig);
    if Data <> nil then
      SexpReleaseFn(Data);
    if Key <> nil then
      SexpReleaseFn(Key);
  end;
end;

function VerifyGuixNarInfoSignatureWithFingerprint(
  const NarInfoText, TrustedKeysDir: RawByteString;
  out SignerKeyName, SignerKeySha256, ErrorText: string
): Boolean;
var
  SignedBody, SignatureValue, KeyLabel, Encoded, SignatureSexp: RawByteString;
  EmbeddedQ, DigestHex, ComputedDigest: RawByteString;
  KeyText, TrustedQ, DataSexp: RawByteString;
  SearchMask, KeyPath: string;
  SR: TSearchRec;
  FindCode: Integer;
  Lib: TLibHandle;
  CheckVersionFn: TGcryCheckVersion;
  SexpNewFn: TGcrySexpNew;
  PkVerifyFn: TGcryPkVerify;
  SexpReleaseFn: TGcrySexpRelease;
  KeyError, VerifyError: string;
begin
  Result := False;
  SignerKeyName := '';
  SignerKeySha256 := '';
  ErrorText := '';

  if Trim(string(TrustedKeysDir)) = '' then
  begin
    ErrorText := 'не задано каталог дов╕рених ключ╕в';
    Exit;
  end;
  if not TrustedPathIsSafe(string(TrustedKeysDir), True, ErrorText) then
    Exit;
  if not SplitNarInfoSignature(NarInfoText, SignedBody, SignatureValue, ErrorText) then
    Exit;
  if not SplitSignatureValue(SignatureValue, KeyLabel, Encoded) then
  begin
    ErrorText := 'Signature ма╓ формат 1;╕м''я-ключа;base64';
    Exit;
  end;
  if not DecodeBase64(Encoded, SignatureSexp) then
  begin
    ErrorText := 'Signature м╕стить некоректний Base64';
    Exit;
  end;
  if not ValidateSignatureSexp(SignatureSexp, EmbeddedQ, DigestHex, ErrorText) then
    Exit;

  ComputedDigest := UpperCase(Sha256String(SignedBody));
  if UpperCase(DigestHex) <> ComputedDigest then
  begin
    ErrorText := 'SHA-256 п╕дписаного блока narinfo не зб╕га╓ться з Signature';
    Exit;
  end;

  DataSexp := '(data (flags rfc6979) (hash sha256 #' +
              ComputedDigest + '#))';

  if not OpenGcrypt(Lib, CheckVersionFn, SexpNewFn, PkVerifyFn,
                    SexpReleaseFn, ErrorText) then
    Exit;
  try
    SearchMask := IncludeTrailingPathDelimiter(string(TrustedKeysDir)) + '*.pub';
    FindCode := FindFirst(SearchMask, faAnyFile, SR);
    if FindCode <> 0 then
    begin
      ErrorText := 'у каталоз╕ дов╕ри нема╓ public key (*.pub)';
      Exit;
    end;
    try
      repeat
        if (SR.Attr and faDirectory) = 0 then
        begin
          KeyPath := IncludeTrailingPathDelimiter(string(TrustedKeysDir)) + SR.Name;
          if not ReadSmallTextFile(KeyPath, KeyText, KeyError) then
          begin
            ErrorText := KeyError;
            Exit;
          end;
          if not ValidateTrustedPublicKey(KeyText, TrustedQ, KeyError) then
          begin
            ErrorText := KeyPath + ': ' + KeyError;
            Exit;
          end;

          { The key embedded in the untrusted signature is only a selector.
            Trust comes exclusively from a public key already in TrustedKeysDir. }
          if UpperCase(TrustedQ) = UpperCase(EmbeddedQ) then
            if VerifyWithTrustedKey(SignatureSexp, DataSexp, KeyText,
              SexpNewFn, PkVerifyFn, SexpReleaseFn, VerifyError) then
            begin
              { Fingerprint these exact bytes: KeyText is the same in-memory
                public key that was validated and passed to libgcrypt. }
              SignerKeySha256 := LowerCase(Sha256String(KeyText));
              if Length(SignerKeySha256) <> 64 then
              begin
                SignerKeySha256 := '';
                ErrorText := 'не вдалося обчислити SHA-256 перев╕реного public key';
                Exit;
              end;
              SignerKeyName := ChangeFileExt(SR.Name, '');
              ErrorText := '';
              Exit(True);
            end;
        end;
        FindCode := FindNext(SR);
      until FindCode <> 0;
    finally
      FindClose(SR);
    end;
  finally
    UnloadLibrary(Lib);
  end;

  ErrorText := 'п╕дпис не п╕дтверджено жодним ключем ╕з каталогу дов╕ри';
end;

function VerifyGuixNarInfoSignature(
  const NarInfoText, TrustedKeysDir: RawByteString;
  out SignerKeyName, ErrorText: string
): Boolean;
var
  IgnoredFingerprint: string;
begin
  Result := VerifyGuixNarInfoSignatureWithFingerprint(
    NarInfoText, TrustedKeysDir, SignerKeyName, IgnoredFingerprint, ErrorText);
end;


function GenerateGuixSigningKeyPair(
  const PrivateKeyPath, PublicKeyPath: RawByteString;
  out ErrorText: string
): Boolean;
var
  Lib: TLibHandle;
  CheckVersionFn: TGcryCheckVersion;
  SexpNewFn: TGcrySexpNew;
  PkVerifyFn: TGcryPkVerify;
  SexpReleaseFn: TGcrySexpRelease;
  PkSignFn: TGcryPkSign;
  PkGenkeyFn: TGcryPkGenkey;
  FindTokenFn: TGcrySexpFindToken;
  SprintFn: TGcrySexpSprint;
  Params, PrivateSexp, PublicSexp, KeyData: Pointer;
  ParamsText, PrivateText, PublicText, KeyQ: RawByteString;
  PathError: string;
begin
  Result := False;
  ErrorText := '';
  Lib := 0;
  Params := nil;
  PrivateSexp := nil;
  PublicSexp := nil;
  KeyData := nil;

  if (Trim(string(PrivateKeyPath)) = '') or
     (Trim(string(PublicKeyPath)) = '') then
  begin
    ErrorText := 'шляхи приватного й публ╕чного ключ╕в обов''язков╕';
    Exit;
  end;
  if ExpandFileName(string(PrivateKeyPath)) =
     ExpandFileName(string(PublicKeyPath)) then
  begin
    ErrorText := 'приватний ╕ публ╕чний ключ╕ мають бути р╕зними файлами';
    Exit;
  end;
  if FileExists(string(PrivateKeyPath)) or FileExists(string(PublicKeyPath)) then
  begin
    ErrorText := 'ключ уже ╕сну╓; генератор н╕коли не перезапису╓ ключ╕';
    Exit;
  end;
  if not DirectoryExists(ExtractFileDir(ExpandFileName(string(PrivateKeyPath)))) or
     not DirectoryExists(ExtractFileDir(ExpandFileName(string(PublicKeyPath)))) then
  begin
    ErrorText := 'каталоги для ключ╕в мають ╕снувати заздалег╕дь';
    Exit;
  end;

  if not OpenGcryptSigner(Lib, CheckVersionFn, SexpNewFn, PkVerifyFn,
    SexpReleaseFn, PkSignFn, PkGenkeyFn, FindTokenFn, SprintFn, ErrorText) then
    Exit;
  try
    ParamsText := '(genkey (ecc (curve Ed25519)))';
    if not NewSexp(ParamsText, SexpNewFn, Params) then
    begin
      ErrorText := 'libgcrypt не прийняв параметри Ed25519 keygen';
      Exit;
    end;
    if PkGenkeyFn(@KeyData, Params) <> 0 then
    begin
      ErrorText := 'libgcrypt не зм╕г згенерувати Guix signing key';
      Exit;
    end;

    PublicSexp := FindTokenFn(KeyData, PChar('public-key'), 10);
    PrivateSexp := FindTokenFn(KeyData, PChar('private-key'), 11);
    if (PublicSexp = nil) or (PrivateSexp = nil) then
    begin
      ErrorText := 'libgcrypt повернув неповну пару ключ╕в';
      Exit;
    end;
    if not SexpToText(PublicSexp, SprintFn, PublicText, ErrorText) or
       not SexpToText(PrivateSexp, SprintFn, PrivateText, ErrorText) then
      Exit;
    if not ValidateTrustedPublicKey(PublicText, KeyQ, ErrorText) then
      Exit;
    if not ValidatePrivateKey(PrivateText, KeyQ, ErrorText) then
      Exit;

    if not WriteExclusiveFile(PrivateKeyPath, PrivateText, &600, &400,
      PathError) then
    begin
      ErrorText := 'приватний ключ: ' + PathError;
      Exit;
    end;
    if not WriteExclusiveFile(PublicKeyPath, PublicText, &600, &444,
      PathError) then
    begin
      DeleteFile(string(PrivateKeyPath));
      ErrorText := 'публ╕чний ключ: ' + PathError;
      Exit;
    end;
    Result := True;
  finally
    if Params <> nil then
      SexpReleaseFn(Params);
    if PrivateSexp <> nil then
      SexpReleaseFn(PrivateSexp);
    if PublicSexp <> nil then
      SexpReleaseFn(PublicSexp);
    if KeyData <> nil then
      SexpReleaseFn(KeyData);
    if Lib <> 0 then
      UnloadLibrary(Lib);
  end;
end;

function SignGuixNarInfo(
  const NarInfoBody, PrivateKeyPath, KeyLabel: RawByteString;
  out SignedNarInfo: RawByteString;
  out ErrorText: string
): Boolean;
var
  SignedBody, TransportTail, PrivateKeyText, KeyQ: RawByteString;
  DigestHex, DataSexpText, SignatureSexpText, SignatureSexPExport: RawByteString;
  RHex, SHex, Base64Value, PublicKeyText: RawByteString;
  Lib: TLibHandle;
  CheckVersionFn: TGcryCheckVersion;
  SexpNewFn: TGcrySexpNew;
  PkVerifyFn: TGcryPkVerify;
  SexpReleaseFn: TGcrySexpRelease;
  PkSignFn: TGcryPkSign;
  PkGenkeyFn: TGcryPkGenkey;
  FindTokenFn: TGcrySexpFindToken;
  SprintFn: TGcrySexpSprint;
  SecretKey, Data, Signature: Pointer;
  VerifyError: string;
begin
  Result := False;
  SignedNarInfo := '';
  ErrorText := '';
  Lib := 0;
  SecretKey := nil;
  Data := nil;
  Signature := nil;

  if not IsSafeSignatureLabel(KeyLabel) then
  begin
    ErrorText := '╕м''я ключа ма╓ бути непорожн╕м ╕ не м╕стити розд╕лювач╕в/керуючих байт╕в';
    Exit;
  end;
  if not SplitUnsignedNarInfo(NarInfoBody, SignedBody, TransportTail, ErrorText) then
    Exit;
  if not ReadPrivateKeyFile(string(PrivateKeyPath), PrivateKeyText, ErrorText) then
    Exit;
  if not ValidatePrivateKey(PrivateKeyText, KeyQ, ErrorText) then
    Exit;

  if not OpenGcryptSigner(Lib, CheckVersionFn, SexpNewFn, PkVerifyFn,
    SexpReleaseFn, PkSignFn, PkGenkeyFn, FindTokenFn, SprintFn, ErrorText) then
    Exit;
  try
    if not NewSexp(PrivateKeyText, SexpNewFn, SecretKey) then
    begin
      ErrorText := 'libgcrypt в╕дхилив приватний ключ';
      Exit;
    end;

    DigestHex := UpperCase(Sha256String(SignedBody));
    if Length(DigestHex) <> 64 then
    begin
      ErrorText := 'не вдалося обчислити SHA-256 п╕дписаного narinfo';
      Exit;
    end;
    DataSexpText := '(data (flags rfc6979) (hash sha256 #' +
      DigestHex + '#))';
    if not NewSexp(DataSexpText, SexpNewFn, Data) then
    begin
      ErrorText := 'libgcrypt в╕дхилив data S-expression для п╕дпису';
      Exit;
    end;
    if PkSignFn(@Signature, Data, SecretKey) <> 0 then
    begin
      ErrorText := 'libgcrypt в╕дмовився п╕дписати narinfo цим ключем';
      Exit;
    end;
    if not SexpToText(Signature, SprintFn, SignatureSexPExport, ErrorText) then
      Exit;
    if not HexFieldPadded64(SignatureSexPExport, '(r #', RHex) or
       not HexFieldPadded64(SignatureSexPExport, '(s #', SHex) then
    begin
      ErrorText := 'libgcrypt повернув п╕дпис без коректних ECDSA r/s';
      Exit;
    end;

    SignatureSexpText :=
      '(signature ' + #10 +
      ' (data ' + #10 +
      '  (flags rfc6979)' + #10 +
      '  (hash sha256 #' + DigestHex + '#)' + #10 +
      '  )' + #10 +
      ' (sig-val ' + #10 +
      '  (ecdsa ' + #10 +
      '   (r #' + RHex + '#)' + #10 +
      '   (s #' + SHex + '#)' + #10 +
      '   )' + #10 +
      '  )' + #10 +
      ' (public-key ' + #10 +
      '  (ecc ' + #10 +
      '   (curve Ed25519)' + #10 +
      '   (q #' + UpperCase(KeyQ) + '#)' + #10 +
      '   )' + #10 +
      '  )' + #10 +
      ' )' + #10;

    PublicKeyText :=
      '(public-key ' + #10 +
      ' (ecc ' + #10 +
      '  (curve Ed25519)' + #10 +
      '  (q #' + UpperCase(KeyQ) + '#)' + #10 +
      '  )' + #10 +
      ' )' + #10;
    if not VerifyWithTrustedKey(SignatureSexpText, DataSexpText,
      PublicKeyText, SexpNewFn, PkVerifyFn, SexpReleaseFn, VerifyError) then
    begin
      ErrorText := 'самоперев╕рка створеного Guix-п╕дпису не пройшла: ' + VerifyError;
      Exit;
    end;

    Base64Value := Base64Encode(SignatureSexpText);
    if Base64Value = '' then
    begin
      ErrorText := 'не вдалося закодувати Guix Signature у Base64';
      Exit;
    end;
    SignedNarInfo := SignedBody + 'Signature: 1;' + KeyLabel + ';' +
      Base64Value + #10 + TransportTail;
    if Length(SignedNarInfo) > 1024 * 1024 then
    begin
      SignedNarInfo := '';
      ErrorText := 'п╕дписаний narinfo перевищу╓ 1 MiB';
      Exit;
    end;
    Result := True;
  finally
    if SecretKey <> nil then
      SexpReleaseFn(SecretKey);
    if Data <> nil then
      SexpReleaseFn(Data);
    if Signature <> nil then
      SexpReleaseFn(Signature);
    if Lib <> 0 then
      UnloadLibrary(Lib);
  end;
end;
end.
