{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Рядки коду Pascal: порожні рядки й коментарі не рахуються. Міра розміру
  програми для графіків складності: пояснення коду не робить його складнішим.
  Вжиток: wsm_code_lines ФАЙЛ...  Друкує одне число, суму по всіх файлах. }
program wsm_code_lines;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

type
  TState = (sCode, sBrace, sParen);

var
  Total: LongInt = 0;

procedure CountFile(const Path: string);
var
  F: Text;
  Line: string;
  State: TState = sCode;
  Depth: LongInt = 0;
  I, N: LongInt;
  HasCode: Boolean;

  function Pair(A, B: Char): Boolean;
  begin
    Result := (I < N) and (Line[I] = A) and (Line[I + 1] = B);
  end;

begin
  Assign(F, Path);
  Reset(F);
  while not Eof(F) do
  begin
    ReadLn(F, Line);
    N := Length(Line);
    I := 1;
    HasCode := False;
    while I <= N do
    begin
      case State of
        { Режим FPC дозволяє вкладені коментарі того самого виду. }
        sBrace:
          begin
            if Line[I] = '{' then Inc(Depth)
            else if Line[I] = '}' then
            begin
              Dec(Depth);
              if Depth = 0 then State := sCode;
            end;
          end;
        sParen:
          if Pair('*', ')') then
          begin
            Inc(I);
            Dec(Depth);
            if Depth = 0 then State := sCode;
          end
          else if Pair('(', '*') then
          begin
            Inc(I);
            Inc(Depth);
          end;
        sCode:
          if Line[I] = '{' then
          begin
            State := sBrace;
            Depth := 1;
          end
          else if Pair('(', '*') then
          begin
            State := sParen;
            Depth := 1;
            Inc(I);
          end
          else if Pair('/', '/') then
            Break
          else if Line[I] = '''' then
          begin
            { Дужки всередині рядка це не коментар. }
            HasCode := True;
            repeat
              Inc(I);
            until (I > N) or (Line[I] = '''');
          end
          else if Line[I] > ' ' then
            HasCode := True;
      end;
      Inc(I);
    end;
    if HasCode then
      Inc(Total);
  end;
  Close(F);
end;

var
  K: LongInt;
begin
  for K := 1 to ParamCount do
    CountFile(ParamStr(K));
  WriteLn(Total);
end.
