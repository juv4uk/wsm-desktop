{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Перевірка Guix narinfo Signature проти ЯВНО переданого каталогу довіри.

  Guix використовує ECDSA над кривою Ed25519 (це НЕ EdDSA/Ed25519).
  Перевірка виконується libgcrypt; приватних ключів цей модуль не читає.

  Безпекові межі:
  - ключ із Signature S-expression сам по собі ніколи не стає довіреним;
  - підпис має збігатися з одним із *.pub у TrustedKeysDir;
  - підписується точний масив байтів до рядка Signature:, включно з LF;
  - після Signature приймаються лише URL/Compression/FileSize: це транспортні, не підписані поля;
  - відсутній/пошкоджений підпис або недоступна криптобібліотека => відмова;
  - каталог довіри має бути захищений власником системи від запису звичайним
    користувачем. Шлях навмисно передається викликачем: системний trust path
    ще не є затвердженим контрактом WSM.

  Зразок API:
    VerifyGuixNarInfoSignature(NarInfoBytes, '/etc/wsm/bazar/trusted-keys',
                               Signer, ErrorText)

  Файл ключа — звичайний Guix public-key S-expression (*.pub).
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit bazar_guix_signature;

interface

function VerifyGuixNarInfoSignature(
  const NarInfoText, TrustedKeysDir: RawByteString;
  out SignerKeyName, ErrorText: string
): Boolean;

implementation

uses
  Classes, SysUtils, DynLibs, bazar_sha256, bazar_nar
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF};

type
  TGcryCheckVersion = function(ReqVersion: PChar): PChar; cdecl;
  TGcrySexpNew = function(RetSexp: PPointer; Buffer: Pointer;
    Buflen: SizeUInt; Autodetect: LongInt): LongWord; cdecl;
  TGcryPkVerify = function(Sig, Data, PKey: Pointer): LongWord; cdecl;
  TGcrySexpRelease = procedure(Sexp: Pointer); cdecl;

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

function IsTransportToken(const Value: RawByteString): Boolean;
var
  I: SizeInt;
begin
  Result := Value <> '';
  for I := 1 to Length(Value) do
    if (Ord(Value[I]) < 33) or (Ord(Value[I]) = 127) then
      Exit(False);
end;

function ValidateNarInfoTransportSuffix(const Suffix: RawByteString;
  out ErrorText: string): Boolean;
var
  P, LineStart, LineEnd, I: SizeInt;
  Line, Value: RawByteString;
  State: Integer;
  FileSizeValue, Digit: QWord;
begin
  Result := False;
  ErrorText := '';
  State := 0;
  P := 1;

  { Guix signs the metadata before Signature. Transport locations follow it
    and may be rewritten independently: URL, Compression, FileSize. Accept
    only complete groups in that order; a signed field after Signature must
    fail closed. }
  while P <= Length(Suffix) do
  begin
    LineStart := P;
    LineEnd := P;
    while (LineEnd <= Length(Suffix)) and
          not (Suffix[LineEnd] in [#10, #13]) do
      Inc(LineEnd);
    Line := Copy(Suffix, LineStart, LineEnd - LineStart);

    if Line <> '' then
    begin
      case State of
        0:
          begin
            if Copy(Line, 1, Length('URL: ')) <> 'URL: ' then
            begin
              ErrorText := 'після Signature дозволено лише транспортні поля URL/Compression/FileSize';
              Exit;
            end;
            Value := Copy(Line, Length('URL: ') + 1,
              Length(Line) - Length('URL: '));
            if not IsTransportToken(Value) then
            begin
              ErrorText := 'порожнє або некоректне транспортне поле URL';
              Exit;
            end;
            State := 1;
          end;
        1:
          begin
            if Copy(Line, 1, Length('Compression: ')) <> 'Compression: ' then
            begin
              ErrorText := 'після URL очікувалося поле Compression';
              Exit;
            end;
            Value := Copy(Line, Length('Compression: ') + 1,
              Length(Line) - Length('Compression: '));
            if not IsTransportToken(Value) then
            begin
              ErrorText := 'порожнє або некоректне поле Compression';
              Exit;
            end;
            State := 2;
          end;
        2:
          begin
            if Copy(Line, 1, Length('FileSize: ')) <> 'FileSize: ' then
            begin
              ErrorText := 'після Compression очікувалося поле FileSize';
              Exit;
            end;
            Value := Copy(Line, Length('FileSize: ') + 1,
              Length(Line) - Length('FileSize: '));
            if (Value = '') or (Length(Value) > 20) then
            begin
              ErrorText := 'некоректне транспортне поле FileSize';
              Exit;
            end;
            FileSizeValue := 0;
            for I := 1 to Length(Value) do
            begin
              if not (Value[I] in ['0'..'9']) then
              begin
                ErrorText := 'некоректне транспортне поле FileSize';
                Exit;
              end;
              Digit := QWord(Ord(Value[I]) - Ord('0'));
              if FileSizeValue > (High(QWord) - Digit) div 10 then
              begin
                ErrorText := 'переповнення транспортного поля FileSize';
                Exit;
              end;
              FileSizeValue := FileSizeValue * 10 + Digit;
            end;
            if FileSizeValue = 0 then
            begin
              ErrorText := 'транспортне поле FileSize має бути додатним';
              Exit;
            end;
            State := 0;
          end;
      end;
    end;

    if LineEnd > Length(Suffix) then
      Break;
    P := LineEnd + 1;
    if (Suffix[LineEnd] = #13) and (P <= Length(Suffix)) and
       (Suffix[P] = #10) then
      Inc(P);
  end;

  if State <> 0 then
  begin
    ErrorText := 'неповна група транспортних полів після Signature';
    Exit;
  end;
  Result := True;
end;

function SplitNarInfoSignature(const NarInfo: RawByteString;
  out SignedBody, SignatureValue: RawByteString;
  out ErrorText: string): Boolean;
var
  I, LineStart, LineEnd, AfterLine: SizeInt;
  Line, TransportSuffix: RawByteString;
begin
  Result := False;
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

  LineEnd := Length(NarInfo) + 1;
  AfterLine := Length(NarInfo) + 1;
  for I := LineStart to Length(NarInfo) do
    if NarInfo[I] in [#10, #13] then
    begin
      LineEnd := I;
      AfterLine := I + 1;
      if (NarInfo[I] = #13) and (AfterLine <= Length(NarInfo)) and
         (NarInfo[AfterLine] = #10) then
        Inc(AfterLine);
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

  SignatureValue := Copy(Line, Length('Signature: ') + 1,
    Length(Line) - Length('Signature: '));
  if SignatureValue = '' then
  begin
    ErrorText := 'порожнє поле Signature';
    Exit;
  end;

  TransportSuffix := Copy(NarInfo, AfterLine,
    Length(NarInfo) - AfterLine + 1);
  if not ValidateNarInfoTransportSuffix(TransportSuffix, ErrorText) then
    Exit;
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
        ErrorText := 'розмір public key має бути в межах 1..65536 байтів';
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
    ErrorText := 'довірений файл має бути лише Guix public-key для Ed25519 curve';
    Exit;
  end;
  if not HexField(KeyText, '(q #', KeyQ) then
  begin
    ErrorText := 'у довіреному public key некоректне поле q';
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

function VerifyGuixNarInfoSignature(
  const NarInfoText, TrustedKeysDir: RawByteString;
  out SignerKeyName, ErrorText: string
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
    ErrorText := 'Signature має формат 1;ім’я-ключа;base64';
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
  try
    SearchMask := IncludeTrailingPathDelimiter(string(TrustedKeysDir)) + '*.pub';
    FindCode := FindFirst(SearchMask, faAnyFile, SR);
    if FindCode <> 0 then
    begin
      ErrorText := 'у каталозі довіри немає public key (*.pub)';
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

  ErrorText := 'підпис не підтверджено жодним ключем із каталогу довіри';
end;

end.
