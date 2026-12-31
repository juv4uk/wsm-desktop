{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Перевірка Guix narinfo Signature проти ЯВНО переданого каталогу довіри.

  Guix використовує ECDSA над кривою Ed25519 (це НЕ EdDSA/Ed25519).
  Перевірка й створення підпису виконується libgcrypt; приватний ключ
  читається лише для FPC publisher і тільки з POSIX mode 0400/0600.

  Безпекові межі:
  - ключ із Signature S-expression сам по собі ніколи не стає довіреним;
  - підпис має збігатися з одним із *.pub у TrustedKeysDir;
  - підписується точний масив байтів до рядка Signature:, включно з LF;
  - до Signature обов'язково мають бути рівно по одному StorePath, NarHash,
    References; transport metadata після Signature дозволені;
  - відсутній/пошкоджений підпис або недоступна криптобібліотека => відмова;
  - keygen ніколи не перезаписує ключі; приватний ключ створюється mode 0400;
  - каталог довіри має бути захищений власником системи від запису звичайним
    користувачем. Шлях навмисно передається викликачем: системний trust path
    ще не є затвердженим контрактом WSM.

  Зразок API:
    VerifyGuixNarInfoSignature(NarInfoBytes, '/etc/wsm/bazar/trusted-keys',
                               Signer, ErrorText)

  Файл ключа - звичайний Guix public-key S-expression ⟨*.pub).
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit bazar_guix_signature;

interface


function VerifyGuixNarInfoSignature(
  const NarInfoText, TrustedKeysDir: RawByteString;
  var SignerKeyName, ErrorText: string
): Boolean;

{ Same verification, returning the SHA-256 of the exact trusted key bytes that
  libgcrypt actually used. Avoids reopening the key path after verification. }
function VerifyGuixNarInfoSignatureWithFingerprint(
  const NarInfoText, TrustedKeysDir: RawByteString;
  var SignerKeyName, SignerKeySha256, ErrorText: string
): Boolean;

{ Чистий рядок - лише шістнадцяткові цифри, не порожній. }
function IsHexText(const Value: RawByteString): Boolean;
{ Поле підпису - недовірений метаданий рядок: без ';' і керуючих байтів. }
function IsSafeSignatureLabel(const Value: RawByteString): Boolean;

{ Create a fresh Guix-compatible Ed25519-curve ECDSA key pair with exclusive,
  owner-only private-key creation. Existing paths are never overwritten. }
function GenerateGuixSigningKeyPair(
  const PrivateKeyPath, PublicKeyPath: RawByteString;
  var ErrorText: string
): Boolean;

{ Sign the signed prefix of an unsigned narinfo body, then insert Signature:
  immediately after References and before transport metadata. The private key
  must be a regular owner-controlled file with no group/other permissions. }
function SignGuixNarInfo(
  const NarInfoBody, PrivateKeyPath, KeyLabel: RawByteString;
  var SignedNarInfo: RawByteString;
  var ErrorText: string
): Boolean;

{ Поле "(name БАЙТИ)" із S-expression як 64 шістнадцяткові цифри. Байти віддає
  розбирач libgcrypt: надрукований ним текст не завжди має вигляд #hex# (друковані
  байти він пише словом або рядком у лапках). Коротше за 32 байти значення
  доповнюється нулями зліва; менше за MinBytes відхиляється. }
function GcryptFieldHex(const SexpText, Name: RawByteString; MinBytes: LongInt;
  var Hex: RawByteString): Boolean;

implementation

uses
  Classes, SysUtils, DynLibs, bazar_sha256, bazar_nar, bazar_hex
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF};

{ FPC 3.2.2 не має fpFsync у BaseUnix, а 3.3.1 має. Щоб юніт збирався
  обома, кличе posix fsync напряму - він є в glibc і в musl. }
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
  TGcrySexpNthData = function(List: Pointer; Number: LongInt;
    DataLength: PSizeUInt): PByte; cdecl;

function CountOccurrences(const Text, Needle: RawByteString): LongInt;
var
  I, LastStart: SizeInt;
begin
  CountOccurrences := 0;
  if (Text = '') or (Needle = '') or (Length(Needle) > Length(Text)) then
    Exit;
  { Linear scan: metadata is untrusted and capped at 1 MiB; avoid repeated
    tail copies that turn an adversarial repeated marker into quadratic work. }
  LastStart := Length(Text) - Length(Needle) + 1;
  for I := 1 to LastStart do
    if CompareMem(@Text[I], @Needle[1], Length(Needle)) then
      Inc(CountOccurrences);
end;

function IsHexText(const Value: RawByteString): Boolean;
begin
  { Обидва регістри, будь-яка довжина - як було. }
  IsHexText := IsHexAny(Value);
end;

function IsSafeSignatureLabel(const Value: RawByteString): Boolean;
var
  I: SizeInt;
begin
  { The field is untrusted metadata, not an identity. Permit ordinary UTF-8
    labels but reject separators and control bytes that break field parsing. }
  IsSafeSignatureLabel := Value <> '';
  for I := 1 to Length(Value) do
    if (Value[I] = ';') or (Ord(Value[I]) < 33) or (Ord(Value[I]) = 127) then
      begin IsSafeSignatureLabel := False; Exit; end;
end;

function HexField(const SexpText, Marker: RawByteString;
  var HexValue: RawByteString): Boolean;
var
  P, Q: SizeInt;
  Tail: RawByteString;
begin
  HexValue := '';
  HexField := False;
  if CountOccurrences(SexpText, Marker) <> 1 then
    Exit;
  P := Pos(Marker, SexpText);
  Inc(P, Length(Marker));
  Tail := Copy(SexpText, P, Length(SexpText) - P + 1);
  Q := Pos('#)', Tail);
  if Q <= 1 then
    Exit;
  HexValue := Copy(Tail, 1, Q - 1);
  HexField := (Length(HexValue) = 64) and IsHexText(HexValue);
end;

function DecodeBase64(const Encoded: RawByteString;
  var Decoded: RawByteString): Boolean;
var
  I, OutAt, V0, V1, V2, V3: SizeInt;
  C0, C1, C2, C3: AnsiChar;

  function ValueOf(C: AnsiChar): LongInt;
  begin
    case C of
      'A'..'Z': ValueOf := Ord(C) - Ord('A');
      'a'..'z': ValueOf := Ord(C) - Ord('a') + 26;
      '0'..'9': ValueOf := Ord(C) - Ord('0') + 52;
      '+': ValueOf := 62;
      '/': ValueOf := 63;
    else
      ValueOf := -1;
    end;
  end;

begin
  Decoded := '';
  DecodeBase64 := False;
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
  DecodeBase64 := True;
end;

function HasRequiredSignedFields(const SignedBody: RawByteString;
  var ErrorText: string): Boolean;
var
  StartAt, LineEnd, Colon: SizeInt;
  Line, Key, Value: RawByteString;
  StorePathCount, NarHashCount, ReferencesCount: LongInt;
begin
  HasRequiredSignedFields := False;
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
            ErrorText := 'підписаний StorePath має містити непорожнє значення';
            Exit;
          end;
        end
        else if Key = 'NarHash' then
        begin
          Inc(NarHashCount);
          if (Value = '') or (Value[1] <> ' ') or
             (Length(Value) = 1) then
          begin
            ErrorText := 'підписаний NarHash має містити непорожнє значення';
            Exit;
          end;
        end
        else if Key = 'References' then
        begin
          Inc(ReferencesCount);
          if (Value = '') or (Value[1] <> ' ') then
          begin
            ErrorText := 'підписаний References має мати формат поля narinfo';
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
    ErrorText := 'перед Signature має бути рівно одне поле StorePath';
    Exit;
  end;
  if NarHashCount <> 1 then
  begin
    ErrorText := 'перед Signature має бути рівно одне поле NarHash';
    Exit;
  end;
  if ReferencesCount <> 1 then
  begin
    ErrorText := 'перед Signature має бути рівно одне поле References';
    Exit;
  end;
  HasRequiredSignedFields := True;
end;

function SplitNarInfoSignature(const NarInfo: RawByteString;
  var SignedBody, SignatureValue: RawByteString;
  var ErrorText: string): Boolean;
var
  I, LineStart, LineEnd: SizeInt;
  Line: RawByteString;
begin
  SplitNarInfoSignature := False;
  SignedBody := '';
  SignatureValue := '';
  ErrorText := '';

  if CountOccurrences(NarInfo, 'Signature:') <> 1 then
  begin
    ErrorText := 'narinfo має містити рівно одне поле Signature';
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
    ErrorText := 'Signature не починається з нового рядка';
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
    ErrorText := 'підписаний блок narinfo має завершуватися LF';
    Exit;
  end;
  if not HasRequiredSignedFields(SignedBody, ErrorText) then
    Exit;

  SignatureValue := Copy(Line, Length('Signature: ') + 1,
    Length(Line) - Length('Signature: '));
  if SignatureValue = '' then
  begin
    ErrorText := 'порожнє поле Signature';
    Exit;
  end;
  SplitNarInfoSignature := True;
end;

function SplitSignatureValue(const Value: RawByteString;
  var KeyLabel, EncodedSexp: RawByteString): Boolean;
var
  P1, P2: SizeInt;
begin
  SplitSignatureValue := False;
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
  SplitSignatureValue := IsSafeSignatureLabel(KeyLabel) and (EncodedSexp <> '');
end;

function IsAsciiSexp(const Text: RawByteString): Boolean;
var
  I: SizeInt;
begin
  IsAsciiSexp := Text <> '';
  for I := 1 to Length(Text) do
    if (Ord(Text[I]) > 126) or
       ((Ord(Text[I]) < 32) and not (Text[I] in [#9, #10, #13])) then
      begin IsAsciiSexp := False; Exit; end;
end;

function ValidateSignatureSexp(const SexpText: RawByteString;
  var EmbeddedKeyQ, DigestHex: RawByteString;
  var ErrorText: string): Boolean;
var
  RHex, SHex: RawByteString;
begin
  ValidateSignatureSexp := False;
  EmbeddedKeyQ := '';
  DigestHex := '';
  ErrorText := '';

  if not IsAsciiSexp(SexpText) then
  begin
    ErrorText := 'Signature S-expression містить не-ASCII байти';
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
    ErrorText := 'непідтримувана або неоднозначна Guix Signature S-expression';
    Exit;
  end;

  if not HexField(SexpText, '(hash sha256 #', DigestHex) or
     not HexField(SexpText, '(r #', RHex) or
     not HexField(SexpText, '(s #', SHex) or
     not HexField(SexpText, '(q #', EmbeddedKeyQ) then
  begin
    ErrorText := 'Signature має некоректні SHA-256, r, s або q';
    Exit;
  end;

  ValidateSignatureSexp := True;
end;

function TrustedPathIsSafe(const Path: string; ExpectDirectory: Boolean;
  var ErrorText: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
{$ENDIF}
begin
  TrustedPathIsSafe := False;
  ErrorText := '';
  if ExpectDirectory then
  begin
    if IsLink(Path) or not DirectoryExists(Path) then
    begin
      ErrorText := 'каталог довіри не знайдено або це symlink: ' + Path;
      Exit;
    end;
  end
  else if not IsRegularFile(Path) then
  begin
    ErrorText := 'довірений ключ має бути звичайним файлом без symlink або special node: ' + Path;
    Exit;
  end;

{$IFDEF UNIX}
  if fpLStat(Path, St) <> 0 then
  begin
    ErrorText := 'не вдалося перевірити власника та права довіреного шляху: ' + Path;
    Exit;
  end;
  if (St.st_uid <> 0) and (St.st_uid <> fpGetEuid) then
  begin
    ErrorText := 'довірений шлях має належати root або поточному користувачу: ' + Path;
    Exit;
  end;
  { POSIX 0022: group-write or other-write. Owner write is allowed, but
    neither a shared group nor an unrelated user may replace trusted keys. }
  if (St.st_mode and &0022) <> 0 then
  begin
    ErrorText := 'довірений шлях не може бути доступним на запис групі чи всім: ' + Path;
    Exit;
  end;
{$ENDIF}
  TrustedPathIsSafe := True;
end;

function ReadSmallTextFile(const Path: string;
  var Text: RawByteString; var ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  ReadSmallTextFile := False;
  Text := '';
  ErrorText := '';
  if not TrustedPathIsSafe(Path, False, ErrorText) then
    Exit;
  { У FPC mode немає try..except..finally (#3417): потік звільняється на
    кожному шляху явно, а безпечність шляху вже перевірено вище. }
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  if (F.Size <= 0) or (F.Size > 65536) then
  begin
    ErrorText := 'розмір public key має бути в межах 1..65536 байтів';
    F.Free;
    Exit;
  end;
  SetLength(Text, F.Size);
  F.ReadBuffer(Text[1], Length(Text));
  F.Free;
  ReadSmallTextFile := True;
end;

function ValidateTrustedPublicKey(const KeyText: RawByteString;
  var KeyQ: RawByteString; var ErrorText: string): Boolean;
begin
  ValidateTrustedPublicKey := False;
  KeyQ := '';
  ErrorText := '';
  if not IsAsciiSexp(KeyText) or
     (CountOccurrences(KeyText, '(public-key') <> 1) or
     (CountOccurrences(KeyText, '(curve Ed25519)') <> 1) or
     (CountOccurrences(KeyText, '(d #') <> 0) or
     (CountOccurrences(KeyText, '(private-key') <> 0) then
  begin
    ErrorText := 'довірений файл має бути лише Guix public-key для Ed25519 curve';
    Exit;
  end;
  if not HexField(KeyText, '(q #', KeyQ) then
  begin
    ErrorText := 'у довіреному public key некоректне поле q';
    Exit;
  end;
  ValidateTrustedPublicKey := True;
end;

function OpenGcrypt(var Lib: TLibHandle;
  var CheckVersionFn: TGcryCheckVersion;
  var SexpNewFn: TGcrySexpNew;
  var PkVerifyFn: TGcryPkVerify;
  var SexpReleaseFn: TGcrySexpRelease;
  var ErrorText: string): Boolean;
begin
  OpenGcrypt := False;
  Lib := 0;
  CheckVersionFn := nil;
  SexpNewFn := nil;
  PkVerifyFn := nil;
  SexpReleaseFn := nil;
  ErrorText := '';

  {$IFDEF WSM_WASI}
  ErrorText := 'перевірка Guix Signature недоступна в WASI: libgcrypt не підключено';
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
    ErrorText := 'libgcrypt не знайдено; підпис не можна перевірити';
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
    ErrorText := 'libgcrypt не має потрібного набору функцій';
    Exit;
  end;
  if CheckVersionFn(nil) = nil then
  begin
    UnloadLibrary(Lib);
    Lib := 0;
    ErrorText := 'libgcrypt не пройшов перевірку сумісності';
    Exit;
  end;
  OpenGcrypt := True;
end;

function NewSexp(const Text: RawByteString; NewFn: TGcrySexpNew;
  var Sexp: Pointer): Boolean;
begin
  Sexp := nil;
  NewSexp := (Text <> '') and
    (NewFn(@Sexp, Pointer(PChar(Text)), SizeUInt(Length(Text)), 1) = 0) and
    (Sexp <> nil);
end;

function OpenGcryptSigner(var Lib: TLibHandle;
  var CheckVersionFn: TGcryCheckVersion;
  var SexpNewFn: TGcrySexpNew;
  var PkVerifyFn: TGcryPkVerify;
  var SexpReleaseFn: TGcrySexpRelease;
  var PkSignFn: TGcryPkSign;
  var PkGenkeyFn: TGcryPkGenkey;
  var SexpFindTokenFn: TGcrySexpFindToken;
  var SexpNthDataFn: TGcrySexpNthData;
  var ErrorText: string): Boolean;
begin
  OpenGcryptSigner := False;
  PkSignFn := nil;
  PkGenkeyFn := nil;
  SexpFindTokenFn := nil;
  SexpNthDataFn := nil;
  if not OpenGcrypt(Lib, CheckVersionFn, SexpNewFn, PkVerifyFn,
    SexpReleaseFn, ErrorText) then
    Exit;

  PkSignFn := TGcryPkSign(GetProcedureAddress(Lib, 'gcry_pk_sign'));
  PkGenkeyFn := TGcryPkGenkey(GetProcedureAddress(Lib, 'gcry_pk_genkey'));
  SexpFindTokenFn := TGcrySexpFindToken(
    GetProcedureAddress(Lib, 'gcry_sexp_find_token'));
  SexpNthDataFn := TGcrySexpNthData(
    GetProcedureAddress(Lib, 'gcry_sexp_nth_data'));

  if (not Assigned(PkSignFn)) or (not Assigned(PkGenkeyFn)) or
     (not Assigned(SexpFindTokenFn)) or (not Assigned(SexpNthDataFn)) then
  begin
    UnloadLibrary(Lib);
    Lib := 0;
    ErrorText := 'libgcrypt не має функцій Guix keygen/sign';
    Exit;
  end;
  OpenGcryptSigner := True;
end;

function FieldHex(Root: Pointer; const Name: RawByteString; MinBytes: LongInt;
  FindTokenFn: TGcrySexpFindToken; NthDataFn: TGcrySexpNthData;
  ReleaseFn: TGcrySexpRelease; var Hex: RawByteString): Boolean;
var
  Field: Pointer;
  Data: PByte;
  Len: SizeUInt;
  I: LongInt;
begin
  Hex := '';
  FieldHex := False;
  Field := FindTokenFn(Root, PChar(Name), Length(Name));
  if Field = nil then
    Exit;
  { У FPC mode немає try..finally (#3417): поле звільняється після розбору
    на кожному шляху. }
  Len := 0;
  Data := NthDataFn(Field, 1, @Len);
  if (Data <> nil) and (Len >= SizeUInt(MinBytes)) and (Len <= 32) then
  begin
    for I := 0 to LongInt(Len) - 1 do
      Hex := Hex + RawByteString(IntToHex(Data[I], 2));
    while Length(Hex) < 64 do
      Hex := '0' + Hex;
    FieldHex := True;
  end;
  ReleaseFn(Field);
end;

function GcryptFieldHex(const SexpText, Name: RawByteString; MinBytes: LongInt;
  var Hex: RawByteString): Boolean;
var
  Lib: TLibHandle;
  CheckVersionFn: TGcryCheckVersion;
  SexpNewFn: TGcrySexpNew;
  PkVerifyFn: TGcryPkVerify;
  SexpReleaseFn: TGcrySexpRelease;
  PkSignFn: TGcryPkSign;
  PkGenkeyFn: TGcryPkGenkey;
  FindTokenFn: TGcrySexpFindToken;
  NthDataFn: TGcrySexpNthData;
  Sexp: Pointer;
  ErrorText: string;
begin
  Hex := '';
  GcryptFieldHex := False;
  if not OpenGcryptSigner(Lib, CheckVersionFn, SexpNewFn, PkVerifyFn,
    SexpReleaseFn, PkSignFn, PkGenkeyFn, FindTokenFn, NthDataFn, ErrorText) then
    Exit;
  if NewSexp(SexpText, SexpNewFn, Sexp) then
  begin
    GcryptFieldHex := FieldHex(Sexp, Name, MinBytes, FindTokenFn, NthDataFn,
      SexpReleaseFn, Hex);
    SexpReleaseFn(Sexp);
  end;
  UnloadLibrary(Lib);
end;

{ Той самий вигляд, що в libgcrypt і Guix, але байти завжди #hex#. }
function KeyText(const Kind, QHex, DHex: RawByteString): RawByteString;
begin
  KeyText := '(' + Kind + ' ' + #10 + ' (ecc ' + #10 +
    '  (curve Ed25519)' + #10 + '  (q #' + QHex + '#)' + #10;
  if DHex <> '' then
    KeyText := KeyText + '  (d #' + DHex + '#)' + #10;
  KeyText := KeyText + '  )' + #10 + ' )' + #10;
end;

function ReadPrivateKeyFile(const Path: string;
  var KeyText: RawByteString; var ErrorText: string): Boolean;
{$IFDEF UNIX}
var
  FD, CountRead: LongInt;
  St: Stat;
  Offset: SizeInt;
  Ok: Boolean;

  { Тіло винесено в Body: доти воно лежало в try..finally, який прибирав
    ресурси на кожному виході. У FPC mode винятків немає (#3417), тож
    те саме робить прибирання після виклику. }
  function Body: Boolean;
  begin
    Body := False;
    if fpFStat(FD, St) <> 0 then
    begin
      ErrorText := 'не вдалося перевірити відкритий приватний ключ';
      Exit;
    end;
    if not fpS_ISREG(St.st_mode) then
    begin
      ErrorText := 'приватний ключ має бути звичайним файлом';
      Exit;
    end;
    if (St.st_uid <> 0) and (St.st_uid <> fpGetEuid) then
    begin
      ErrorText := 'приватний ключ має належати root або поточному користувачу';
      Exit;
    end;
    if (St.st_mode and &0077) <> 0 then
    begin
      ErrorText := 'приватний ключ не може мати права для групи чи інших користувачів';
      Exit;
    end;
    if (St.st_size <= 0) or (St.st_size > 65536) then
    begin
      ErrorText := 'розмір приватного ключа має бути в межах 1..65536 байтів';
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
        ErrorText := 'не вдалося повністю прочитати приватний ключ';
        Exit;
      end;
      Inc(Offset, CountRead);
    end;
    Body := True;
  end;
{$ENDIF}

begin
  ReadPrivateKeyFile := False;
  KeyText := '';
  ErrorText := '';
{$IFDEF UNIX}
  { Open first, then inspect the same descriptor: lstat(path)+open(path) would
    permit a symlink replacement between the check and the read. }
  FD := fpOpen(PChar(Path), O_RDONLY or O_NOFOLLOW or O_NONBLOCK);
  if FD < 0 then
  begin
    ErrorText := 'не вдалося безпечно відкрити приватний ключ без symlink';
    Exit;
  end;
  Ok := Body;
  fpClose(FD);
  ReadPrivateKeyFile := Ok;
{$ELSE}
  ErrorText := 'читання приватного signing key підтримується лише на POSIX';
  Exit;
{$ENDIF}
end;

function ValidatePrivateKey(const KeyText: RawByteString;
  var KeyQ: RawByteString; var ErrorText: string): Boolean;
var
  SecretD: RawByteString;
begin
  ValidatePrivateKey := False;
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
    ErrorText := 'файл має бути Guix private-key S-expression для Ed25519 curve';
    Exit;
  end;
  if not HexField(KeyText, '(q #', KeyQ) or
     not HexField(KeyText, '(d #', SecretD) then
  begin
    ErrorText := 'приватний ключ має некоректні 32-байтові q або d';
    Exit;
  end;
  ValidatePrivateKey := True;
end;

function WriteExclusiveFile(const Path: RawByteString; const Data: RawByteString;
  CreateMode, FinalMode: Cardinal; var ErrorText: string): Boolean;
{$IFDEF UNIX}
var
  FD, Written: LongInt;
  Offset: SizeInt;
  ParentPath: string;
  ParentSt: Stat;
  Fail: string;
{$ENDIF}
begin
  WriteExclusiveFile := False;
  ErrorText := '';
{$IFDEF UNIX}
  ParentPath := ExtractFileDir(ExpandFileName(string(Path)));
  if (ParentPath = '') or (fpLStat(PChar(ParentPath), ParentSt) <> 0) or
     (not fpS_ISDIR(ParentSt.st_mode)) or
     ((ParentSt.st_uid <> 0) and (ParentSt.st_uid <> fpGetEuid)) or
     ((ParentSt.st_mode and &0022) <> 0) then
  begin
    ErrorText := 'каталог signing key має бути звичайним, контрольованим root/користувачем і не спільним на запис';
    Exit;
  end;
  FD := fpOpen(PChar(Path), O_WRONLY or O_CREAT or O_EXCL, CreateMode);
  if FD < 0 then
  begin
    ErrorText := 'файл уже існує або не вдалося створити його ексклюзивно: ' +
      string(Path);
    Exit;
  end;
  { У FPC mode немає try..except і raise (#3417): відмова накопичується в
    Fail, як раніше приходила винятком, і так само лишає ErrorText. }
  Fail := '';
  Offset := 0;
  while (Fail = '') and (Offset < Length(Data)) do
  begin
    Written := fpWrite(FD, @Data[Offset + 1], Length(Data) - Offset);
    if Written <= 0 then
      Fail := 'помилка запису ключового файла'
    else
      Inc(Offset, Written);
  end;
  if (Fail = '') and (Fsync(FD) <> 0) then
    Fail := 'не вдалося синхронізувати ключовий файл';
  if (Fail = '') and (fpClose(FD) <> 0) then
    Fail := 'не вдалося закрити ключовий файл';
  if Fail = '' then
  begin
    FD := -1;
    { Path-based chmod is safe because the parent directory was lstat-checked
      and is not writable by group/others; O_EXCL created the final node. }
    if fpChmod(PChar(Path), FinalMode) <> 0 then
      Fail := 'не вдалося встановити безпечні права ключового файла'
    else
      WriteExclusiveFile := True;
  end;
  ErrorText := Fail;
  if FD >= 0 then
    fpClose(FD);
  if not WriteExclusiveFile then
    fpUnlink(PChar(Path));
{$ELSE}
  ErrorText := 'створення Guix signing key підтримується лише на POSIX';
{$ENDIF}
end;

function CountFieldLines(const Text, FieldName: RawByteString): LongInt;
var
  StartAt, LineEnd: SizeInt;
  Line: RawByteString;
begin
  CountFieldLines := 0;
  StartAt := 1;
  while StartAt <= Length(Text) do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(Text)) and (Text[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(Text, StartAt, LineEnd - StartAt);
    if Copy(Line, 1, Length(FieldName) + 1) = FieldName + ':' then
      Inc(CountFieldLines);
    if LineEnd > Length(Text) then
      Break;
    StartAt := LineEnd + 1;
  end;
end;

function SplitUnsignedNarInfo(const NarInfoBody: RawByteString;
  var SignedBody, TransportTail: RawByteString;
  var ErrorText: string): Boolean;
var
  StartAt, LineEnd, RefEnd: SizeInt;
  Line: RawByteString;
begin
  SplitUnsignedNarInfo := False;
  SignedBody := '';
  TransportTail := '';
  ErrorText := '';
  if (Length(NarInfoBody) = 0) or (Length(NarInfoBody) > 1024 * 1024) then
  begin
    ErrorText := 'narinfo має бути в межах 1..1048576 байтів';
    Exit;
  end;
  if Pos(#13, NarInfoBody) <> 0 then
  begin
    ErrorText := 'narinfo перед підписом має використовувати канонічні LF';
    Exit;
  end;
  if CountOccurrences(NarInfoBody, 'Signature:') <> 0 then
  begin
    ErrorText := 'SignGuixNarInfo приймає лише narinfo без Signature';
    Exit;
  end;
  if CountFieldLines(NarInfoBody, 'References') <> 1 then
  begin
    ErrorText := 'narinfo має містити рівно одне поле References';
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
        ErrorText := 'рядок References має завершуватися LF';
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
    ErrorText := 'після References потрібні рівно по одному URL, Compression, FileHash і FileSize';
    Exit;
  end;
  SplitUnsignedNarInfo := True;
end;

function Base64Encode(const Data: RawByteString): RawByteString;
const
  Alphabet: RawByteString =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  I, N, A, B, C: SizeInt;
begin
  Base64Encode := '';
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

    Base64Encode := Base64Encode + Alphabet[(A shr 2) + 1] +
      Alphabet[(((A and 3) shl 4) or (B shr 4)) + 1];
    if N > 1 then
      Base64Encode := Base64Encode + Alphabet[(((B and 15) shl 2) or (C shr 6)) + 1]
    else
      Base64Encode := Base64Encode + '=';
    if N > 2 then
      Base64Encode := Base64Encode + Alphabet[(C and 63) + 1]
    else
      Base64Encode := Base64Encode + '=';
    Inc(I, 3);
  end;
end;

function VerifyWithTrustedKey(const SignatureSexp, DataSexp,
  PublicKeyText: RawByteString; SexpNewFn: TGcrySexpNew;
  PkVerifyFn: TGcryPkVerify; SexpReleaseFn: TGcrySexpRelease;
  var ErrorText: string): Boolean;
var
  Sig, Data, Key: Pointer;
  { Тіло винесено в Body: доти воно лежало в try..finally, який прибирав
    ресурси на кожному виході. У FPC mode винятків немає (#3417), тож
    те саме робить прибирання після виклику. }
  function Body: Boolean;
  begin
    Body := False;
    if not NewSexp(SignatureSexp, SexpNewFn, Sig) then
    begin
      ErrorText := 'libgcrypt відхилив Signature S-expression';
      Exit;
    end;
    if not NewSexp(DataSexp, SexpNewFn, Data) then
    begin
      ErrorText := 'libgcrypt відхилив data S-expression';
      Exit;
    end;
    if not NewSexp(PublicKeyText, SexpNewFn, Key) then
    begin
      ErrorText := 'libgcrypt відхилив довірений public key';
      Exit;
    end;
    if PkVerifyFn(Sig, Data, Key) <> 0 then
    begin
      ErrorText := 'libgcrypt: підпис не відповідає довіреному ключу';
      Exit;
    end;
    Body := True;
  end;

begin
  VerifyWithTrustedKey := False;
  ErrorText := '';
  Sig := nil;
  Data := nil;
  Key := nil;
  VerifyWithTrustedKey := Body;
  if Sig <> nil then
    SexpReleaseFn(Sig);
  if Data <> nil then
    SexpReleaseFn(Data);
  if Key <> nil then
    SexpReleaseFn(Key);
end;

function VerifyGuixNarInfoSignatureWithFingerprint(
  const NarInfoText, TrustedKeysDir: RawByteString;
  var SignerKeyName, SignerKeySha256, ErrorText: string
): Boolean;
var
  SignedBody, SignatureValue, KeyLabel, Encoded, SignatureSexp: RawByteString;
  EmbeddedQ, DigestHex, ComputedDigest: RawByteString;
  KeyText, TrustedQ, DataSexp: RawByteString;
  SearchMask, KeyPath: string;
  SR: TSearchRec;
  FindCode: LongInt;
  Lib: TLibHandle;
  CheckVersionFn: TGcryCheckVersion;
  SexpNewFn: TGcrySexpNew;
  PkVerifyFn: TGcryPkVerify;
  SexpReleaseFn: TGcrySexpRelease;
  KeyError, VerifyError: string;
  Found: LongInt;

  { Пошук винесено в Search: доти він лежав у двох вкладених try..finally, які
    закривали пошук і вивантажували libgcrypt на кожному виході. У FPC mode
    винятків немає (#3417), тож те саме робить прибирання після виклику.
    Повертає: 0 — ключ не знайдено, 1 — підпис підтверджено, 2 — відмова. }
  function Search: LongInt;
  begin
    Search := 0;
    repeat
      if (SR.Attr and faDirectory) = 0 then
      begin
        KeyPath := IncludeTrailingPathDelimiter(string(TrustedKeysDir)) + SR.Name;
        if not ReadSmallTextFile(KeyPath, KeyText, KeyError) then
        begin
          ErrorText := KeyError;
          Search := 2;
          Exit;
        end;
        if not ValidateTrustedPublicKey(KeyText, TrustedQ, KeyError) then
        begin
          ErrorText := KeyPath + ': ' + KeyError;
          Search := 2;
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
              ErrorText := 'не вдалося обчислити SHA-256 перевіреного public key';
              Search := 2;
              Exit;
            end;
            SignerKeyName := ChangeFileExt(SR.Name, '');
            ErrorText := '';
            Search := 1;
            Exit;
          end;
      end;
      FindCode := FindNext(SR);
    until FindCode <> 0;
  end;

begin
  VerifyGuixNarInfoSignatureWithFingerprint := False;
  SignerKeyName := '';
  SignerKeySha256 := '';
  ErrorText := '';

  if Trim(string(TrustedKeysDir)) = '' then
  begin
    ErrorText := 'не задано каталог довірених ключів';
    Exit;
  end;
  if not TrustedPathIsSafe(string(TrustedKeysDir), True, ErrorText) then
    Exit;
  if not SplitNarInfoSignature(NarInfoText, SignedBody, SignatureValue, ErrorText) then
    Exit;
  if not SplitSignatureValue(SignatureValue, KeyLabel, Encoded) then
  begin
    ErrorText := 'Signature має формат 1;ім''я-ключа;base64';
    Exit;
  end;
  if not DecodeBase64(Encoded, SignatureSexp) then
  begin
    ErrorText := 'Signature містить некоректний Base64';
    Exit;
  end;
  if not ValidateSignatureSexp(SignatureSexp, EmbeddedQ, DigestHex, ErrorText) then
    Exit;

  ComputedDigest := UpperCase(Sha256String(SignedBody));
  if UpperCase(DigestHex) <> ComputedDigest then
  begin
    ErrorText := 'SHA-256 підписаного блока narinfo не збігається з Signature';
    Exit;
  end;

  DataSexp := '(data (flags rfc6979) (hash sha256 #' +
              ComputedDigest + '#))';

  if not OpenGcrypt(Lib, CheckVersionFn, SexpNewFn, PkVerifyFn,
                    SexpReleaseFn, ErrorText) then
    Exit;
  SearchMask := IncludeTrailingPathDelimiter(string(TrustedKeysDir)) + '*.pub';
  FindCode := FindFirst(SearchMask, faAnyFile, SR);
  if FindCode <> 0 then
  begin
    ErrorText := 'у каталозі довіри немає public key (*.pub)';
    UnloadLibrary(Lib);
    Exit;
  end;
  Found := Search;
  FindClose(SR);
  UnloadLibrary(Lib);
  if Found = 1 then
  begin
    VerifyGuixNarInfoSignatureWithFingerprint := True;
    Exit;
  end;
  if Found = 2 then
    Exit;

  ErrorText := 'підпис не підтверджено жодним ключем із каталогу довіри';
end;

function VerifyGuixNarInfoSignature(
  const NarInfoText, TrustedKeysDir: RawByteString;
  var SignerKeyName, ErrorText: string
): Boolean;
var
  IgnoredFingerprint: string;
begin
  VerifyGuixNarInfoSignature := VerifyGuixNarInfoSignatureWithFingerprint(
    NarInfoText, TrustedKeysDir, SignerKeyName, IgnoredFingerprint, ErrorText);
end;


function GenerateGuixSigningKeyPair(
  const PrivateKeyPath, PublicKeyPath: RawByteString;
  var ErrorText: string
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
  NthDataFn: TGcrySexpNthData;
  Params, PrivateSexp, PublicSexp, KeyData: Pointer;
  ParamsText, PrivateText, PublicText, KeyQ, QHex, DHex: RawByteString;
  PathError: string;
  { Тіло винесено в Body: доти воно лежало в try..finally, який прибирав
    ресурси на кожному виході. У FPC mode винятків немає (#3417), тож
    те саме робить прибирання після виклику. }
  function Body: Boolean;
  begin
    Body := False;
    ParamsText := '(genkey (ecc (curve Ed25519)))';
    if not NewSexp(ParamsText, SexpNewFn, Params) then
    begin
      ErrorText := 'libgcrypt не прийняв параметри Ed25519 keygen';
      Exit;
    end;
    if PkGenkeyFn(@KeyData, Params) <> 0 then
    begin
      ErrorText := 'libgcrypt не зміг згенерувати Guix signing key';
      Exit;
    end;

    PublicSexp := FindTokenFn(KeyData, PChar('public-key'), 10);
    PrivateSexp := FindTokenFn(KeyData, PChar('private-key'), 11);
    if (PublicSexp = nil) or (PrivateSexp = nil) then
    begin
      ErrorText := 'libgcrypt повернув неповну пару ключів';
      Exit;
    end;
    if not FieldHex(PublicSexp, 'q', 32, FindTokenFn, NthDataFn,
         SexpReleaseFn, QHex) or
       not FieldHex(PrivateSexp, 'd', 1, FindTokenFn, NthDataFn,
         SexpReleaseFn, DHex) then
    begin
      ErrorText := 'libgcrypt повернув ключ без коректних q і d';
      Exit;
    end;
    PublicText := KeyText('public-key', QHex, '');
    PrivateText := KeyText('private-key', QHex, DHex);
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
      ErrorText := 'публічний ключ: ' + PathError;
      Exit;
    end;
    Body := True;
  end;

begin
  GenerateGuixSigningKeyPair := False;
  ErrorText := '';
  Lib := 0;
  Params := nil;
  PrivateSexp := nil;
  PublicSexp := nil;
  KeyData := nil;

  if (Trim(string(PrivateKeyPath)) = '') or
     (Trim(string(PublicKeyPath)) = '') then
  begin
    ErrorText := 'шляхи приватного й публічного ключів обов''язкові';
    Exit;
  end;
  if ExpandFileName(string(PrivateKeyPath)) =
     ExpandFileName(string(PublicKeyPath)) then
  begin
    ErrorText := 'приватний і публічний ключі мають бути різними файлами';
    Exit;
  end;
  if FileExists(string(PrivateKeyPath)) or FileExists(string(PublicKeyPath)) then
  begin
    ErrorText := 'ключ уже існує; генератор ніколи не перезаписує ключі';
    Exit;
  end;
  if not DirectoryExists(ExtractFileDir(ExpandFileName(string(PrivateKeyPath)))) or
     not DirectoryExists(ExtractFileDir(ExpandFileName(string(PublicKeyPath)))) then
  begin
    ErrorText := 'каталоги для ключів мають існувати заздалегідь';
    Exit;
  end;

  if not OpenGcryptSigner(Lib, CheckVersionFn, SexpNewFn, PkVerifyFn,
    SexpReleaseFn, PkSignFn, PkGenkeyFn, FindTokenFn, NthDataFn, ErrorText) then
    Exit;
  GenerateGuixSigningKeyPair := Body;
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

function SignGuixNarInfo(
  const NarInfoBody, PrivateKeyPath, KeyLabel: RawByteString;
  var SignedNarInfo: RawByteString;
  var ErrorText: string
): Boolean;
var
  SignedBody, TransportTail, PrivateKeyText, KeyQ: RawByteString;
  DigestHex, DataSexpText, SignatureSexpText: RawByteString;
  RHex, SHex, Base64Value, PublicKeyText: RawByteString;
  Lib: TLibHandle;
  CheckVersionFn: TGcryCheckVersion;
  SexpNewFn: TGcrySexpNew;
  PkVerifyFn: TGcryPkVerify;
  SexpReleaseFn: TGcrySexpRelease;
  PkSignFn: TGcryPkSign;
  PkGenkeyFn: TGcryPkGenkey;
  FindTokenFn: TGcrySexpFindToken;
  NthDataFn: TGcrySexpNthData;
  SecretKey, Data, Signature: Pointer;
  VerifyError: string;
  { Тіло винесено в Body: доти воно лежало в try..finally, який прибирав
    ресурси на кожному виході. У FPC mode винятків немає (#3417), тож
    те саме робить прибирання після виклику. }
  function Body: Boolean;
  begin
    Body := False;
    if not NewSexp(PrivateKeyText, SexpNewFn, SecretKey) then
    begin
      ErrorText := 'libgcrypt відхилив приватний ключ';
      Exit;
    end;

    DigestHex := UpperCase(Sha256String(SignedBody));
    if Length(DigestHex) <> 64 then
    begin
      ErrorText := 'не вдалося обчислити SHA-256 підписаного narinfo';
      Exit;
    end;
    DataSexpText := '(data (flags rfc6979) (hash sha256 #' +
      DigestHex + '#))';
    if not NewSexp(DataSexpText, SexpNewFn, Data) then
    begin
      ErrorText := 'libgcrypt відхилив data S-expression для підпису';
      Exit;
    end;
    if PkSignFn(@Signature, Data, SecretKey) <> 0 then
    begin
      ErrorText := 'libgcrypt відмовився підписати narinfo цим ключем';
      Exit;
    end;
    if not FieldHex(Signature, 'r', 1, FindTokenFn, NthDataFn,
         SexpReleaseFn, RHex) or
       not FieldHex(Signature, 's', 1, FindTokenFn, NthDataFn,
         SexpReleaseFn, SHex) then
    begin
      ErrorText := 'libgcrypt повернув підпис без коректних ECDSA r/s';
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
      ErrorText := 'самоперевірка створеного Guix-підпису не пройшла: ' + VerifyError;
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
      ErrorText := 'підписаний narinfo перевищує 1 MiB';
      Exit;
    end;
    Body := True;
  end;

begin
  SignGuixNarInfo := False;
  SignedNarInfo := '';
  ErrorText := '';
  Lib := 0;
  SecretKey := nil;
  Data := nil;
  Signature := nil;

  if not IsSafeSignatureLabel(KeyLabel) then
  begin
    ErrorText := 'ім''я ключа має бути непорожнім і не містити розділювачів/керуючих байтів';
    Exit;
  end;
  if not SplitUnsignedNarInfo(NarInfoBody, SignedBody, TransportTail, ErrorText) then
    Exit;
  if not ReadPrivateKeyFile(string(PrivateKeyPath), PrivateKeyText, ErrorText) then
    Exit;
  if not ValidatePrivateKey(PrivateKeyText, KeyQ, ErrorText) then
    Exit;

  if not OpenGcryptSigner(Lib, CheckVersionFn, SexpNewFn, PkVerifyFn,
    SexpReleaseFn, PkSignFn, PkGenkeyFn, FindTokenFn, NthDataFn, ErrorText) then
    Exit;
  SignGuixNarInfo := Body;
  if SecretKey <> nil then
    SexpReleaseFn(SecretKey);
  if Data <> nil then
    SexpReleaseFn(Data);
  if Signature <> nil then
    SexpReleaseFn(Signature);
  if Lib <> 0 then
    UnloadLibrary(Lib);
end;
end.
