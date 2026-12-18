{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Читання стану служб Shepherd (ADR 0026), лише читання.

  Демон Shepherd слуха╓ сокет Unix ╕ говорить S-виразами (протокол верс╕╖ 0, перев╕рено за
  джерелами Shepherd 1.0.9, яким збира╓ться образ): кл╕╓нт пише
    (shepherd-command (version 0) (action status) (service root) (arguments ()) (directory "/"))
  ╕ чита╓
    (reply (version 0) (result ((<служба> <служба> ...))) (error #f) (messages (...)))
  Тут: мала п╕дмножина S-вираз╕в без залежностей, складання команди, розб╕р в╕дпов╕д╕ в перел╕к
  служб ╕ виклик сокета. Н╕чого, кр╕м "status", не надсила╓ться; д╕й над службами тут нема.
}
unit vy_shepherd;

{$mode objfpc}{$H+}

interface

const
  SxMaxText = 262144;    { довша в╕дпов╕дь вважа╓ться хибною }
  SxMaxNodes = 20000;
  SxMaxDepth = 24;
  ShMax = 64;            { служб у перел╕ку }
  ShSocketPath = '/var/run/shepherd/socket';

  SxList = 0;
  SxAtom = 1;
  SxStr = 2;

type
  TSxNode = record
    Kind: Byte;
    Text: string;
    First, Next: LongInt;     { перша дитина, наступний брат; -1 нема }
  end;

  TSxTree = record
    Count: LongInt;
    N: array of TSxNode;      { N[0] це невидимий список верхнього р╕вня }
  end;

  TShService = record
    Name: string[31];
    Status: string[15];       { running, stopped, starting, stopping }
    Respawn, OneShot, Enabled, Transient: Boolean;
    Failures: LongInt;        { невдалих запуск╕в }
    Msg: string[63];          { останн╓ пов╕домлення служби }
  end;

  TShList = record
    Count: LongInt;           { ск╕льки в Item }
    Total: LongInt;           { ск╕льки служб у в╕дпов╕д╕ (може бути б╕льше ShMax) }
    Item: array[0..ShMax - 1] of TShService;
  end;

{ Чи можна припиняти читання в╕дпов╕д╕: ╓ хоч один вираз, рядки закрит╕, незакритих дужок нема.
  Зайва закривна теж завершу╓ читання; в╕дхиля╓ ╖╖ SxParse. }
function SxBalanced(const S: string): Boolean;
{ Розбира╓ S у дерево. Поверта╓ '' або опис помилки. }
function SxParse(const S: string; out T: TSxTree): string;
function SxChild(const T: TSxTree; Node: LongInt): LongInt;
function SxNextOf(const T: TSxTree; Node: LongInt): LongInt;
{ Дитина списку Node, що сама список ╕з першим атомом Key; -1, якщо нема. }
function SxFindList(const T: TSxTree; Node: LongInt; const Key: string): LongInt;

{ Текст команди "status" для служби root. }
function ShStatusCommand: string;
{ Розбира╓ в╕дпов╕дь Shepherd на "status". Поверта╓ '' або опис помилки. }
function ShParseStatus(const Reply: string; out L: TShList): string;
{ Коротка назва стану (рядок списку обмежений 47 байтами): працю╓, зупинена, зб╕й, виконана, старту╓, зупинка. }
function ShStateName(const S: TShService): string;
{ Один рядок списку: "+ vyshnia: працю╓". }
function ShLine(const S: TShService): string;
{ Порядок показу: спершу збо╖, дал╕ пром╕жн╕ стани, зупинен╕, а за ними працююч╕, за назвою. }
procedure ShSort(var L: TShList);
{ Зверта╓ться до сокета Path, надсила╓ Cmd, чита╓ в╕дпов╕дь до завершення виразу. }
function ShQuery(const Path, Cmd: string; out Reply: string): string;
{ Усе разом: запит "status" ╕ розб╕р. }
function ShStatus(const Path: string; out L: TShList): string;

implementation

uses
  vy_text
  {$IFDEF UNIX}, BaseUnix, Sockets{$ENDIF};

function IsSpace(C: Char): Boolean;
begin
  Result := C in [#9, #10, #13, ' '];
end;

function SxBalanced(const S: string): Boolean;
var
  I, Depth: LongInt;
  InStr: Boolean;
  Seen: Boolean;
begin
  Depth := 0;
  InStr := False;
  Seen := False;
  I := 1;
  while I <= Length(S) do
  begin
    if InStr then
    begin
      if S[I] = '\' then
        Inc(I)
      else if S[I] = '"' then
        InStr := False;
    end
    else
      case S[I] of
        '"': begin InStr := True; Seen := True; end;
        '(': begin Inc(Depth); Seen := True; end;
        ')': Dec(Depth);
      else
        if not IsSpace(S[I]) then
          Seen := True;
      end;
    Inc(I);
  end;
  Result := Seen and (Depth <= 0) and (not InStr);
end;

function SxParse(const S: string; out T: TSxTree): string;
var
  P, Depth, Cur: LongInt;
  Par, Last: array[0..SxMaxDepth] of LongInt;
  Buf: string;

  function NewNode(AKind: Byte; const AText: string): LongInt;
  begin
    if T.Count >= SxMaxNodes then
      Exit(-1);
    if T.Count >= Length(T.N) then
      SetLength(T.N, Length(T.N) * 2 + 16);
    T.N[T.Count].Kind := AKind;
    T.N[T.Count].Text := AText;
    T.N[T.Count].First := -1;
    T.N[T.Count].Next := -1;
    Result := T.Count;
    Inc(T.Count);
    if Last[Depth] < 0 then
      T.N[Par[Depth]].First := Result
    else
      T.N[Last[Depth]].Next := Result;
    Last[Depth] := Result;
  end;

begin
  Result := '';
  T.Count := 0;
  SetLength(T.N, 0);
  if Length(S) > SxMaxText then
    Exit(#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$D8' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1'');
  SetLength(T.N, 16);
  T.N[0].Kind := SxList;
  T.N[0].Text := '';
  T.N[0].First := -1;
  T.N[0].Next := -1;
  T.Count := 1;
  Depth := 0;
  Par[0] := 0;
  Last[0] := -1;
  P := 1;
  while P <= Length(S) do
  begin
    if IsSpace(S[P]) then
      Inc(P)
    else if S[P] = '(' then
    begin
      if Depth >= SxMaxDepth then
        Exit(#$D7#$C9#$D2#$C1#$DA#$C9' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$A6' '#$CE#$C1#$C4#$D4#$CF' '#$C7#$CC#$C9#$C2#$CF#$CB#$CF'');
      Cur := NewNode(SxList, '');
      if Cur < 0 then
        Exit(#$D5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$A6' '#$CE#$C1#$C4#$D4#$CF' '#$C2#$C1#$C7#$C1#$D4#$CF' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7'');
      Inc(Depth);
      Par[Depth] := Cur;
      Last[Depth] := -1;
      Inc(P);
    end
    else if S[P] = ')' then
    begin
      if Depth = 0 then
        Exit(#$DA#$C1#$CA#$D7#$C1' '#$DA#$C1#$CB#$D2#$C9#$D7#$CE#$C1' '#$C4#$D5#$D6#$CB#$C1'');
      Dec(Depth);
      Inc(P);
    end
    else if S[P] = '"' then
    begin
      Buf := '';
      Inc(P);
      while (P <= Length(S)) and (S[P] <> '"') do
      begin
        if (S[P] = '\') and (P < Length(S)) then
        begin
          Inc(P);
          case S[P] of
            'n': Buf := Buf + #10;
            't': Buf := Buf + #9;
          else
            Buf := Buf + S[P];
          end;
        end
        else
          Buf := Buf + S[P];
        Inc(P);
      end;
      if P > Length(S) then
        Exit(#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'');
      Inc(P);
      if NewNode(SxStr, Buf) < 0 then
        Exit(#$D5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$A6' '#$CE#$C1#$C4#$D4#$CF' '#$C2#$C1#$C7#$C1#$D4#$CF' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7'');
    end
    else
    begin
      Buf := '';
      while (P <= Length(S)) and (not IsSpace(S[P])) and (not (S[P] in ['(', ')', '"'])) do
      begin
        Buf := Buf + S[P];
        Inc(P);
      end;
      if NewNode(SxAtom, Buf) < 0 then
        Exit(#$D5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$A6' '#$CE#$C1#$C4#$D4#$CF' '#$C2#$C1#$C7#$C1#$D4#$CF' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7'');
    end;
  end;
  if Depth <> 0 then
    Exit(#$D7#$C9#$D2#$C1#$DA' '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$CF': '#$C4#$D5#$D6#$CB#$C9' '#$CE#$C5' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'');
  if T.N[0].First < 0 then
    Exit(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$D8'');
end;

function SxChild(const T: TSxTree; Node: LongInt): LongInt;
begin
  if (Node < 0) or (Node >= T.Count) then
    Exit(-1);
  Result := T.N[Node].First;
end;

function SxNextOf(const T: TSxTree; Node: LongInt): LongInt;
begin
  if (Node < 0) or (Node >= T.Count) then
    Exit(-1);
  Result := T.N[Node].Next;
end;

function SxFindList(const T: TSxTree; Node: LongInt; const Key: string): LongInt;
var
  C, K: LongInt;
begin
  C := SxChild(T, Node);
  while C >= 0 do
  begin
    if T.N[C].Kind = SxList then
    begin
      K := SxChild(T, C);
      if (K >= 0) and (T.N[K].Kind = SxAtom) and (T.N[K].Text = Key) then
        Exit(C);
    end;
    C := SxNextOf(T, C);
  end;
  Result := -1;
end;

function ShStatusCommand: string;
begin
  Result := '(shepherd-command (version 0) (action status) (service root) (arguments ()) (directory "/"))' + #10;
end;

{ Значення за ключем: (key X ...) поверта╓ вузол X. }
function ValueOf(const T: TSxTree; Node: LongInt; const Key: string): LongInt;
var
  L: LongInt;
begin
  L := SxFindList(T, Node, Key);
  if L < 0 then
    Exit(-1);
  Result := SxNextOf(T, SxChild(T, L));
end;

function CountKids(const T: TSxTree; Node: LongInt): LongInt;
var
  C: LongInt;
begin
  Result := 0;
  if (Node < 0) or (T.N[Node].Kind <> SxList) then
    Exit;
  C := SxChild(T, Node);
  while C >= 0 do
  begin
    Inc(Result);
    C := SxNextOf(T, C);
  end;
end;

{ Останн╕й рядок чи атом у п╕ддерев╕ (пов╕домлення можуть бути парами). }
function LastText(const T: TSxTree; Node: LongInt): string;
var
  C: LongInt;
  R: string;
begin
  Result := '';
  if Node < 0 then
    Exit;
  if T.N[Node].Kind <> SxList then
    Exit(T.N[Node].Text);
  C := SxChild(T, Node);
  while C >= 0 do
  begin
    R := LastText(T, C);
    if R <> '' then
      Result := R;
    C := SxNextOf(T, C);
  end;
end;

function IsTrue(const T: TSxTree; Node: LongInt): Boolean;
begin
  Result := (Node >= 0) and (T.N[Node].Kind = SxAtom) and (T.N[Node].Text = '#t');
end;

function Flatten(const T: TSxTree; Node: LongInt; Max: LongInt): string;
var
  C: LongInt;
begin
  Result := '';
  if (Node < 0) or (Max <= 0) then
    Exit;
  if T.N[Node].Kind <> SxList then
    Exit(T.N[Node].Text);
  C := SxChild(T, Node);
  while (C >= 0) and (Max > 0) do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + Flatten(T, C, Max - 1);
    Dec(Max);
    C := SxNextOf(T, C);
  end;
end;

function ShParseStatus(const Reply: string; out L: TShList): string;
var
  T: TSxTree;
  Rep, Res, Lst, Svc, V, P, E: LongInt;
  Err: string;
begin
  Result := '';
  L.Count := 0;
  L.Total := 0;
  Err := SxParse(Reply, T);
  if Err <> '' then
    Exit(Err);
  Rep := SxChild(T, 0);
  if (T.N[Rep].Kind <> SxList) or (SxChild(T, Rep) < 0) or (T.N[SxChild(T, Rep)].Text <> 'reply') then
    Exit(#$C3#$C5' '#$CE#$C5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$D8' Shepherd');
  E := ValueOf(T, Rep, 'error');
  if (E >= 0) and not ((T.N[E].Kind = SxAtom) and (T.N[E].Text = '#f')) then
    Exit('Shepherd '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$D7' '#$D0#$CF#$CD#$C9#$CC#$CB#$CF#$C0': ' + Flatten(T, E, 4));
  Res := ValueOf(T, Rep, 'result');
  if (Res < 0) or (T.N[Res].Kind <> SxList) then
    Exit(#$D5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$A6' '#$CE#$C5#$CD#$C1#$A4' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$D5' '#$D3#$CC#$D5#$D6#$C2'');
  { result це (ПЕРЕЛ╤К): шука╓мо перел╕к, елементи якого починаються з╕ слова service }
  Lst := SxChild(T, Res);
  if (Lst >= 0) and (T.N[Lst].Kind = SxList) then
  begin
    Svc := SxChild(T, Lst);
    if not ((Svc >= 0) and (T.N[Svc].Kind = SxList) and (SxChild(T, Svc) >= 0) and
            (T.N[SxChild(T, Svc)].Text = 'service')) then
      Lst := Res;     { служби прямо в result }
  end
  else
    Lst := Res;
  Svc := SxChild(T, Lst);
  while Svc >= 0 do
  begin
    if (T.N[Svc].Kind = SxList) and (SxChild(T, Svc) >= 0) and (T.N[SxChild(T, Svc)].Text = 'service') then
    begin
      Inc(L.Total);
      if L.Count < ShMax then
      begin
        with L.Item[L.Count] do
        begin
          V := ValueOf(T, Svc, 'provides');
          P := SxChild(T, V);
          if (V >= 0) and (P >= 0) then
            Name := Utf8SafeTruncate(T.N[P].Text, 31)
          else
            Name := '?';
          V := ValueOf(T, Svc, 'status');
          if (V >= 0) and (T.N[V].Kind = SxAtom) then
            Status := Copy(T.N[V].Text, 1, 15)
          else
            Status := '?';
          Respawn := IsTrue(T, ValueOf(T, Svc, 'respawn?'));
          OneShot := IsTrue(T, ValueOf(T, Svc, 'one-shot?'));
          Enabled := IsTrue(T, ValueOf(T, Svc, 'enabled?'));
          Transient := IsTrue(T, ValueOf(T, Svc, 'transient?'));
          Failures := CountKids(T, ValueOf(T, Svc, 'startup-failures'));
          Msg := Utf8SafeTruncate(LastText(T, ValueOf(T, Svc, 'recent-messages')), 63);
        end;
        Inc(L.Count);
      end;
    end;
    Svc := SxNextOf(T, Svc);
  end;
  if L.Total = 0 then
    Exit(#$D5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$A6' '#$CE#$C5#$CD#$C1#$A4' '#$D6#$CF#$C4#$CE#$CF#$A7' '#$D3#$CC#$D5#$D6#$C2#$C9'');
end;

function ShStateName(const S: TShService): string;
begin
  if S.Status = 'running' then
    Result := #$D0#$D2#$C1#$C3#$C0#$A4''
  else if S.Status = 'starting' then
    Result := #$D3#$D4#$C1#$D2#$D4#$D5#$A4''
  else if S.Status = 'stopping' then
    Result := #$DA#$D5#$D0#$C9#$CE#$CB#$C1''
  else if S.Status = 'stopped' then
  begin
    if S.Failures > 0 then
      Result := #$DA#$C2#$A6#$CA''
    else if S.OneShot then
      Result := #$D7#$C9#$CB#$CF#$CE#$C1#$CE#$C1''
    else
      Result := #$DA#$D5#$D0#$C9#$CE#$C5#$CE#$C1'';
  end
  else
    Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF'';
end;

function Rank(const S: TShService): LongInt;
begin
  if (S.Status = 'stopped') and (S.Failures > 0) then
    Result := 0
  else if (S.Status = 'starting') or (S.Status = 'stopping') then
    Result := 1
  else if (S.Status = 'stopped') and (not S.OneShot) then
    Result := 2
  else if S.Status = 'running' then
    Result := 4
  else
    Result := 3;
end;

function ShLine(const S: TShService): string;
var
  Mark: string;
begin
  case Rank(S) of
    0: Mark := '! ';
    1: Mark := '^ ';
    4: Mark := '+ ';
  else
    Mark := '- ';
  end;
  Result := Mark + Copy(string(S.Name), 1, 26) + ': ' + ShStateName(S);
end;

procedure ShSort(var L: TShList);
var
  I, J: LongInt;
  X: TShService;
begin
  for I := 1 to L.Count - 1 do
  begin
    X := L.Item[I];
    J := I - 1;
    while (J >= 0) and ((Rank(L.Item[J]) > Rank(X)) or
          ((Rank(L.Item[J]) = Rank(X)) and (L.Item[J].Name > X.Name))) do
    begin
      L.Item[J + 1] := L.Item[J];
      Dec(J);
    end;
    L.Item[J + 1] := X;
  end;
end;

function ShQuery(const Path, Cmd: string; out Reply: string): string;
{$IFDEF UNIX}
var
  Sock, N: LongInt;
  Addr: TUnixSockAddr;
  Tv: TTimeVal;
  Buf: array[0..4095] of Byte;
  Chunk: string;
begin
  Reply := '';
  Result := '';
  if Length(Path) >= SizeOf(Addr.path) then
    Exit(#$DB#$CC#$D1#$C8' '#$C4#$CF' '#$D3#$CF#$CB#$C5#$D4#$C1' '#$CE#$C1#$C4#$D4#$CF' '#$C4#$CF#$D7#$C7#$C9#$CA'');
  Sock := fpSocket(AF_UNIX, SOCK_STREAM, 0);
  if Sock < 0 then
    Exit(#$D3#$CF#$CB#$C5#$D4' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'');
  try
    FillChar(Addr, SizeOf(Addr), 0);
    Addr.family := AF_UNIX;
    Move(Path[1], Addr.path[0], Length(Path));
    if fpConnect(Sock, @Addr, SizeOf(Addr)) <> 0 then
      Exit('Shepherd '#$CE#$C5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' ('#$D3#$CF#$CB#$C5#$D4' ' + Path + ')');
    Tv.tv_sec := 3;
    Tv.tv_usec := 0;
    fpSetSockOpt(Sock, SOL_SOCKET, SO_RCVTIMEO, @Tv, SizeOf(Tv));
    fpSetSockOpt(Sock, SOL_SOCKET, SO_SNDTIMEO, @Tv, SizeOf(Tv));
    if fpSend(Sock, @Cmd[1], Length(Cmd), 0) <> Length(Cmd) then
      Exit(#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$CE#$C5' '#$CE#$C1#$C4#$A6#$D3#$CC#$C1#$CE#$CF'');
    while True do
    begin
      N := fpRecv(Sock, @Buf[0], SizeOf(Buf), 0);
      if N <= 0 then
        Break;
      SetString(Chunk, PChar(@Buf[0]), N);
      Reply := Reply + Chunk;
      if Length(Reply) > SxMaxText then
        Exit(#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$D8' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C1'');
      if SxBalanced(Reply) then
        Break;
    end;
    if not SxBalanced(Reply) then
      Result := #$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$D8' Shepherd '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$CF' '#$C1#$C2#$CF' '#$CE#$C5' '#$CE#$C1#$C4#$A6#$CA#$DB#$CC#$C1' '#$D7#$DE#$C1#$D3#$CE#$CF'';
  finally
    fpClose(Sock);
  end;
end;
{$ELSE}
begin
  Reply := '';
  Result := #$DA#$D7''''#$D1#$DA#$CF#$CB' '#$A6#$DA' Shepherd '#$A4' '#$CC#$C9#$DB#$C5' '#$D7' Linux';
end;
{$ENDIF}

function ShStatus(const Path: string; out L: TShList): string;
var
  Reply: string;
begin
  L.Count := 0;
  L.Total := 0;
  Result := ShQuery(Path, ShStatusCommand, Reply);
  if Result <> '' then
    Exit;
  Result := ShParseStatus(Reply, L);
  if Result = '' then
    ShSort(L);
end;

end.
