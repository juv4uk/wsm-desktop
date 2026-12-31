{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Читання стану служб Shepherd (ADR 0026), лише читання.

  Демон Shepherd слухає сокет Unix і говорить S-виразами (протокол версії 0, перевірено за
  джерелами Shepherd 1.0.9, яким збирається образ): клієнт пише
    (shepherd-command (version 0) (action status) (service root) (arguments ()) (directory "/"))
  і читає
    (reply (version 0) (result ((<служба> <служба> ...))) (error #f) (messages (...)))
  Чиста граматика й дерево S-виразів винесені в vy_sexpr. Цей модуль лише
  складає команду, розбирає відповідь у перелік служб і викликає сокет.
  Нічого, крім "status", не надсилається; дій над службами тут нема.
}
unit vy_shepherd;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  ShMax = 64;            { служб у переліку }
  ShSocketPath = '/var/run/shepherd/socket';

type
  TShService = record
    Name: string[31];
    Status: string[15];       { running, stopped, starting, stopping }
    Respawn, OneShot, Enabled, Transient: Boolean;
    Failures: LongInt;        { невдалих запусків }
    Msg: string[63];          { останнє повідомлення служби }
  end;

  TShList = record
    Count: LongInt;           { скільки в Item }
    Total: LongInt;           { скільки служб у відповіді (може бути більше ShMax) }
    Item: array[0..ShMax - 1] of TShService;
  end;

{ Текст команди "status" для служби root. }
function ShStatusCommand: string;
{ Розбирає відповідь Shepherd на "status". Повертає '' або опис помилки. }
function ShParseStatus(const Reply: string; var L: TShList): string;
{ Коротка назва стану (рядок списку обмежений 47 байтами): працює, зупинена, збій, виконана, стартує, зупинка. }
{ Один рядок списку: "+ vyshnia: працює". }
function ShLine(const S: TShService): string;
{ Порядок показу: спершу збої, далі проміжні стани, зупинені, а за ними працюючі, за назвою. }
procedure ShSort(var L: TShList);
{ Звертається до сокета Path, надсилає Cmd, читає відповідь до завершення виразу. }
function ShQuery(const Path, Cmd: string; var Reply: string): string;
{ Усе разом: запит "status" і розбір. }
function ShStatus(const Path: string; var L: TShList): string;

implementation

uses
  vy_text, vy_sexpr
  {$IFDEF UNIX}
    {$IFNDEF WSM_KERNEL}, BaseUnix, Sockets{$ENDIF}
  {$ENDIF};

function ShStatusCommand: string;
begin
  ShStatusCommand := '(shepherd-command (version 0) (action status) (service root) (arguments ()) (directory "/"))' + #10;
end;

{ Значення за ключем: (key X ...) повертає вузол X. }
function ValueOf(const T: TSxTree; Node: LongInt; const Key: string): LongInt;
var
  L: LongInt;
begin
  L := SxFindList(T, Node, Key);
  if L < 0 then
    Exit(-1);
  ValueOf := SxNextOf(T, SxChild(T, L));
end;

function CountKids(const T: TSxTree; Node: LongInt): LongInt;
var
  C: LongInt;
begin
  CountKids := 0;
  if (Node < 0) or (T.N[Node].Kind <> SxList) then
    Exit;
  C := SxChild(T, Node);
  while C >= 0 do
  begin
    Inc(CountKids);
    C := SxNextOf(T, C);
  end;
end;

{ Останній рядок чи атом у піддереві (повідомлення можуть бути парами). }
function LastText(const T: TSxTree; Node: LongInt): string;
var
  C: LongInt;
  R: string;
begin
  LastText := '';
  if Node < 0 then
    Exit;
  if T.N[Node].Kind <> SxList then
    Exit(T.N[Node].Text);
  C := SxChild(T, Node);
  while C >= 0 do
  begin
    R := LastText(T, C);
    if R <> '' then
      LastText := R;
    C := SxNextOf(T, C);
  end;
end;

function IsTrue(const T: TSxTree; Node: LongInt): Boolean;
begin
  IsTrue := (Node >= 0) and (T.N[Node].Kind = SxAtom) and (T.N[Node].Text = '#t');
end;

function Flatten(const T: TSxTree; Node: LongInt; Max: LongInt): string;
var
  C: LongInt;
begin
  Flatten := '';
  if (Node < 0) or (Max <= 0) then
    Exit;
  if T.N[Node].Kind <> SxList then
    Exit(T.N[Node].Text);
  C := SxChild(T, Node);
  while (C >= 0) and (Max > 0) do
  begin
    if Flatten <> '' then
      Flatten := Flatten + ' ';
    Flatten := Flatten + Flatten(T, C, Max - 1);
    Dec(Max);
    C := SxNextOf(T, C);
  end;
end;

function ShParseStatus(const Reply: string; var L: TShList): string;
var
  T: TSxTree;
  Rep, Res, Lst, Svc, V, P, E: LongInt;
  Err: string;
begin
  ShParseStatus := '';
  L.Count := 0;
  L.Total := 0;
  Err := SxParse(Reply, T);
  if Err <> '' then
    Exit(Err);
  Rep := SxChild(T, 0);
  if (T.N[Rep].Kind <> SxList) or (SxChild(T, Rep) < 0) or (T.N[SxChild(T, Rep)].Text <> 'reply') then
    Exit('це не відповідь Shepherd');
  E := ValueOf(T, Rep, 'error');
  if (E >= 0) and not ((T.N[E].Kind = SxAtom) and (T.N[E].Text = '#f')) then
    Exit('Shepherd відповів помилкою: ' + Flatten(T, E, 4));
  Res := ValueOf(T, Rep, 'result');
  if (Res < 0) or (T.N[Res].Kind <> SxList) then
    Exit('у відповіді немає переліку служб');
  { result це (ПЕРЕЛІК): шукаємо перелік, елементи якого починаються зі слова service }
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
        V := ValueOf(T, Svc, 'provides');
        P := SxChild(T, V);
        if (V >= 0) and (P >= 0) then
          L.Item[L.Count].Name := Utf8SafeTruncate(T.N[P].Text, 31)
        else
          L.Item[L.Count].Name := '?';
        V := ValueOf(T, Svc, 'status');
        if (V >= 0) and (T.N[V].Kind = SxAtom) then
          L.Item[L.Count].Status := Copy(T.N[V].Text, 1, 15)
        else
          L.Item[L.Count].Status := '?';
        L.Item[L.Count].Respawn := IsTrue(T, ValueOf(T, Svc, 'respawn?'));
        L.Item[L.Count].OneShot := IsTrue(T, ValueOf(T, Svc, 'one-shot?'));
        L.Item[L.Count].Enabled := IsTrue(T, ValueOf(T, Svc, 'enabled?'));
        L.Item[L.Count].Transient := IsTrue(T, ValueOf(T, Svc, 'transient?'));
        L.Item[L.Count].Failures := CountKids(T, ValueOf(T, Svc, 'startup-failures'));
        L.Item[L.Count].Msg := Utf8SafeTruncate(LastText(T, ValueOf(T, Svc, 'recent-messages')), 63);
        Inc(L.Count);
      end;
    end;
    Svc := SxNextOf(T, Svc);
  end;
  if L.Total = 0 then
    Exit('у відповіді немає жодної служби');
end;

function ShStateName(const S: TShService): string;
begin
  if S.Status = 'running' then
    ShStateName := 'працює'
  else if S.Status = 'starting' then
    ShStateName := 'стартує'
  else if S.Status = 'stopping' then
    ShStateName := 'зупинка'
  else if S.Status = 'stopped' then
  begin
    if S.Failures > 0 then
      ShStateName := 'збій'
    else if S.OneShot then
      ShStateName := 'виконана'
    else
      ShStateName := 'зупинена';
  end
  else
    ShStateName := 'невідомо';
end;

function Rank(const S: TShService): LongInt;
begin
  if (S.Status = 'stopped') and (S.Failures > 0) then
    Rank := 0
  else if (S.Status = 'starting') or (S.Status = 'stopping') then
    Rank := 1
  else if (S.Status = 'stopped') and (not S.OneShot) then
    Rank := 2
  else if S.Status = 'running' then
    Rank := 4
  else
    Rank := 3;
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
  ShLine := Mark + Copy(string(S.Name), 1, 26) + ': ' + ShStateName(S);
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

function ShQuery(const Path, Cmd: string; var Reply: string): string;
{$IFDEF UNIX}
{$IFNDEF WSM_KERNEL}
var
  Sock, N: LongInt;
  Addr: TUnixSockAddr;
  Tv: TTimeVal;
  Buf: array[0..4095] of Byte;
  Chunk: string;

  { Закрити сокет і повернути повідомлення. Доти тут був блок винятків із
    finally, а в FPC mode винятків немає (#3413): кожен вихід закриває
    сокет сам. }
  function Done(const Msg: string): string;
  begin
    fpClose(Sock);
    Done := Msg;
  end;

begin
  Reply := '';
  ShQuery := '';
  if Length(Path) >= SizeOf(Addr.path) then
    Exit('шлях до сокета надто довгий');
  Sock := fpSocket(AF_UNIX, SOCK_STREAM, 0);
  if Sock < 0 then
    Exit('сокет не створено');
  FillChar(Addr, SizeOf(Addr), 0);
  Addr.family := AF_UNIX;
  Move(Path[1], Addr.path[0], Length(Path));
  if fpConnect(Sock, @Addr, SizeOf(Addr)) <> 0 then
    Exit(Done('Shepherd не відповідає (сокет ' + Path + ')'));
  Tv.tv_sec := 3;
  Tv.tv_usec := 0;
  fpSetSockOpt(Sock, SOL_SOCKET, SO_RCVTIMEO, @Tv, SizeOf(Tv));
  fpSetSockOpt(Sock, SOL_SOCKET, SO_SNDTIMEO, @Tv, SizeOf(Tv));
  if fpSend(Sock, @Cmd[1], Length(Cmd), 0) <> Length(Cmd) then
    Exit(Done('команду не надіслано'));
  while True do
  begin
    N := fpRecv(Sock, @Buf[0], SizeOf(Buf), 0);
    if N <= 0 then
      Break;
    SetString(Chunk, PChar(@Buf[0]), N);
    Reply := Reply + Chunk;
    if Length(Reply) > SxMaxText then
      Exit(Done('відповідь завелика'));
    if SxBalanced(Reply) then
      Break;
  end;
  if not SxBalanced(Reply) then
    ShQuery := 'відповідь Shepherd обірвано або не надійшла вчасно';
  fpClose(Sock);
end;
{$ELSE}
begin
  Reply := '';
  ShQuery := 'зв''язок із Shepherd у ядрі недоступний';
end;
{$ENDIF}
{$ELSE}
begin
  Reply := '';
  ShQuery := 'зв''язок із Shepherd є лише в Linux';
end;
{$ENDIF}

function ShStatus(const Path: string; var L: TShList): string;
var
  Reply: string;
begin
  L.Count := 0;
  L.Total := 0;
  ShStatus := ShQuery(Path, ShStatusCommand, Reply);
  if ShStatus <> '' then
    Exit;
  ShStatus := ShParseStatus(Reply, L);
  if ShStatus = '' then
    ShSort(L);
end;

end.
