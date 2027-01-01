{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Строга перевірка тексту JSON без винятків (RFC 8259): межі глибини й
  довжини повідомлення, потім повний розбір до GetJSON. Виділено з
  vy_mcp_host.pas за правилом 4 #3390: розбір JSON не знає про MCP, а
  vy_mcp_host лише викликає його перед розбором повідомлення.
}
unit vy_mcp_json;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  McpMaxMessageBytes = 32768;
  McpMaxJsonDepth = 24;

{ Межі повідомлення й глибини вкладеності: дешева перевірка до розбору. }
function JsonBoundsOk(const S: string): Boolean;

{ Строгий розбір JSON без винятків (RFC 8259): перевіряє текст до GetJSON,
  щоб у режимі fpc не ловити виняток. }
function JsonWellFormed(const S: string): Boolean;

implementation

function JsonBoundsOk(const S: string): Boolean;
var
  I, Depth: LongInt;
  InString, Escaped: Boolean;
  Stack: array[0..McpMaxJsonDepth - 1] of Char;
begin
  JsonBoundsOk := False;
  if (Length(S) = 0) or (Length(S) > McpMaxMessageBytes) then
    Exit;
  Depth := 0;
  InString := False;
  Escaped := False;
  for I := 1 to Length(S) do
  begin
    if InString then
    begin
      if Escaped then
        Escaped := False
      else if S[I] = '\' then
        Escaped := True
      else if S[I] = '"' then
        InString := False;
    end
    else
      case S[I] of
        '"': InString := True;
        '{', '[':
          begin
            if Depth >= McpMaxJsonDepth then
              Exit;
            Stack[Depth] := S[I];
            Inc(Depth);
          end;
        '}', ']':
          begin
            if Depth <= 0 then
              Exit;
            Dec(Depth);
            if ((S[I] = '}') and (Stack[Depth] <> '{')) or
               ((S[I] = ']') and (Stack[Depth] <> '[')) then
              Exit;
          end;
      end;
  end;
  JsonBoundsOk := (Depth = 0) and not InString and not Escaped;
end;

{ Строгий розбір JSON без винятків: у FPC mode немає try, тож коректність
  перевіряється до GetJSON. Граматика RFC 8259. Окрім синтаксису, ловить те,
  на чому GetJSON кидає виняток: дублі ключів (у тім числі після \u),
  самотню високу половину сурогатної пари й наддовге число. }
function JsonWellFormed(const S: string): Boolean;
var
  P, N: LongInt;

  procedure SkipWs;
  begin
    while (P <= N) and (S[P] in [' ', #9, #10, #13]) do
      Inc(P);
  end;

  function HexVal(C: Char): LongInt;
  begin
    case C of
      '0'..'9': HexVal := Ord(C) - Ord('0');
      'a'..'f': HexVal := Ord(C) - Ord('a') + 10;
      'A'..'F': HexVal := Ord(C) - Ord('A') + 10;
    else
      HexVal := -1;
    end;
  end;

  function ReadHex4(var Code: LongInt): Boolean;
  var
    K, D: LongInt;
  begin
    ReadHex4 := False;
    Code := 0;
    if P + 3 > N then
      Exit;
    for K := 0 to 3 do
    begin
      D := HexVal(S[P + K]);
      if D < 0 then
        Exit;
      Code := Code * 16 + D;
    end;
    Inc(P, 4);
    ReadHex4 := True;
  end;

  procedure AppendCodePoint(var Text: string; Code: LongInt);
  begin
    if Code < $80 then
      Text := Text + Chr(Code)
    else if Code < $800 then
      Text := Text + Chr($C0 or (Code shr 6)) + Chr($80 or (Code and $3F))
    else if Code < $10000 then
      Text := Text + Chr($E0 or (Code shr 12)) +
        Chr($80 or ((Code shr 6) and $3F)) + Chr($80 or (Code and $3F))
    else
      Text := Text + Chr($F0 or (Code shr 18)) +
        Chr($80 or ((Code shr 12) and $3F)) +
        Chr($80 or ((Code shr 6) and $3F)) + Chr($80 or (Code and $3F));
  end;

  { Читає рядок у лапках у Text уже розкодованим: ключі порівнюються за
    значенням, як їх порівнює GetJSON. }
  function ParseString(var Text: string): Boolean;
  var
    Code, Low: LongInt;
  begin
    ParseString := False;
    Text := '';
    if (P > N) or (S[P] <> '"') then
      Exit;
    Inc(P);
    while P <= N do
    begin
      if S[P] = '"' then
      begin
        Inc(P);
        Exit(True);
      end;
      if S[P] = '\' then
      begin
        Inc(P);
        if P > N then
          Exit;
        case S[P] of
          '"': begin Text := Text + '"'; Inc(P); end;
          '\': begin Text := Text + '\'; Inc(P); end;
          '/': begin Text := Text + '/'; Inc(P); end;
          'b': begin Text := Text + #8; Inc(P); end;
          'f': begin Text := Text + #12; Inc(P); end;
          'n': begin Text := Text + #10; Inc(P); end;
          'r': begin Text := Text + #13; Inc(P); end;
          't': begin Text := Text + #9; Inc(P); end;
          'u':
            begin
              Inc(P);
              if not ReadHex4(Code) then
                Exit;
              if (Code >= $D800) and (Code <= $DBFF) then
              begin
                { Висока половина сурогата без пари валить GetJSON. }
                if (P > N) or (S[P] <> '\') then
                  Exit;
                Inc(P);
                if (P > N) or (S[P] <> 'u') then
                  Exit;
                Inc(P);
                if not ReadHex4(Low) then
                  Exit;
                if (Low < $DC00) or (Low > $DFFF) then
                  Exit;
                AppendCodePoint(Text, $10000 + ((Code - $D800) shl 10) + (Low - $DC00));
              end
              else
                AppendCodePoint(Text, Code);
            end;
        else
          Exit;
        end;
      end
      else if S[P] < ' ' then
        Exit
      else
      begin
        Text := Text + S[P];
        Inc(P);
      end;
    end;
  end;

  function ParseNumber: Boolean;
  var
    Start: LongInt;
  begin
    ParseNumber := False;
    Start := P;
    if (P <= N) and (S[P] = '-') then
      Inc(P);
    if P > N then
      Exit;
    if S[P] = '0' then
      Inc(P)
    else if S[P] in ['1'..'9'] then
    begin
      Inc(P);
      while (P <= N) and (S[P] in ['0'..'9']) do
        Inc(P);
    end
    else
      Exit;
    if (P <= N) and (S[P] = '.') then
    begin
      Inc(P);
      if (P > N) or not (S[P] in ['0'..'9']) then
        Exit;
      while (P <= N) and (S[P] in ['0'..'9']) do
        Inc(P);
    end;
    if (P <= N) and (S[P] in ['e', 'E']) then
    begin
      Inc(P);
      if (P <= N) and (S[P] in ['+', '-']) then
        Inc(P);
      if (P > N) or not (S[P] in ['0'..'9']) then
        Exit;
      while (P <= N) and (S[P] in ['0'..'9']) do
        Inc(P);
    end;
    { GetJSON кидає "Number is not an integer or real number", коли токен
      довший за ~260 символів; беремо 250 із запасом. }
    ParseNumber := (P - Start) <= 250;
  end;

  function ParseValue: Boolean;
  var
    Key, Dummy: string;
    Keys: array of string;
    KeyCount, K: LongInt;
  begin
    ParseValue := False;
    SkipWs;
    if P > N then
      Exit;
    case S[P] of
      '{':
        begin
          Inc(P);
          SkipWs;
          KeyCount := 0;
          Keys := nil;
          if (P <= N) and (S[P] = '}') then
          begin
            Inc(P);
            Exit(True);
          end;
          while True do
          begin
            SkipWs;
            if not ParseString(Key) then
              Exit;
            { GetJSON кидає на дублі ключа, тож і ми відхиляємо. }
            for K := 0 to KeyCount - 1 do
              if Keys[K] = Key then
                Exit;
            SetLength(Keys, KeyCount + 1);
            Keys[KeyCount] := Key;
            Inc(KeyCount);
            SkipWs;
            if (P > N) or (S[P] <> ':') then
              Exit;
            Inc(P);
            if not ParseValue() then
              Exit;
            SkipWs;
            if P > N then
              Exit;
            if S[P] = ',' then
              Inc(P)
            else if S[P] = '}' then
            begin
              Inc(P);
              Exit(True);
            end
            else
              Exit;
          end;
        end;
      '[':
        begin
          Inc(P);
          SkipWs;
          if (P <= N) and (S[P] = ']') then
          begin
            Inc(P);
            Exit(True);
          end;
          while True do
          begin
            if not ParseValue() then
              Exit;
            SkipWs;
            if P > N then
              Exit;
            if S[P] = ',' then
              Inc(P)
            else if S[P] = ']' then
            begin
              Inc(P);
              Exit(True);
            end
            else
              Exit;
          end;
        end;
      '"':
        ParseValue := ParseString(Dummy);
      't':
        begin
          ParseValue := Copy(S, P, 4) = 'true';
          if ParseValue then
            Inc(P, 4);
        end;
      'f':
        begin
          ParseValue := Copy(S, P, 5) = 'false';
          if ParseValue then
            Inc(P, 5);
        end;
      'n':
        begin
          ParseValue := Copy(S, P, 4) = 'null';
          if ParseValue then
            Inc(P, 4);
        end;
    else
      ParseValue := ParseNumber();
    end;
  end;

begin
  P := 1;
  N := Length(S);
  JsonWellFormed := ParseValue();
  if JsonWellFormed then
  begin
    SkipWs;
    JsonWellFormed := P > N;
  end;
end;

end.
