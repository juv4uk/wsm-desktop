{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  vy_card: картка пакета, тобто те, що пакет може заявити системі про себе.

  Це правила системи, а не інсталятора: назва, значок 32x32, вікна, меню, типи файлів і права.
  Модуль чистий: нічого не читає з диска, лише розбирає й перевіряє текст. Читає файл той, хто
  викликає (bazar при встановленні, система при показі стола).

  Формат: "ключ=значення", рядок з # це коментар. Перший ключ - версія формату:
    card=1 - попередній формат, без оголошення залежностей;
    card=2 - той самий набір правил плюс needs.N=<ім'я-версія-7hex> і hw=v1..v4.
  Якщо hw відсутнє, пакет має базовий клас v1.
  needs.N нумерується від 1 без пропусків; кожен ID вказує на точну теку пакета
  у /bazar. Пошук сумісної версії та автоматичне завантаження не виконуються.
  Суворий розбір: невідомий ключ, повтор, діра в нумерації й значення поза межами
  відхиляють усю картку. Нові можливості потребують нової версії card.
  Права: усе, чого в картці нема, заборонено; кожне право має скінченний перелік значень.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit vy_card;

interface

uses
  vy_package_id;

const
  CardWinMax = 8;       { вікон у картці }
  CardMenuMax = 10;     { меню (як MenuTitles у вікнах) }
  CardItemMax = 16;     { пунктів у меню (як MenuItemMax) }
  CardIconSize = 32;    { значок 32x32, ADR про значки }
  CardNeedMax = 32;     { точних залежностей у картці }
  { id + version + 7-hex hash and separators; граматика живе у vy_package_id. }
  CardPackageIdMax = PackageIdMax;

type
  TCardRight = (crScreen, crKeyboard, crClock, crFiles, crNet);

  TCardWin = record
    Title: string;
    W, H: LongInt;
    Resize, DeskIcon: Boolean;
  end;

  TCardItem = record
    Text, Hint, Command: string;
    Separator: Boolean;
  end;

  TCardMenu = record
    Title: string;
    Count: LongInt;
    Items: array[0..CardItemMax - 1] of TCardItem;
  end;

  TCard = record
    Id, Version, Title, Licence, Icon, Run, Opens: string;
    FormatVersion, NeedCount: LongInt;
    HardwareLevel: Byte;  { 1..4 = x86-64-v1..v4; відсутнє поле означає v1 }
    Needs: array[0..CardNeedMax - 1] of string;  { точні ID: ім'я-версія-7hex }
    System: LongInt;      { версія правил системи: мажор*1000+мінор, з "0.1" це 1 }
    WinCount: LongInt;
    Win: array[0..CardWinMax - 1] of TCardWin;
    MenuCount: LongInt;
    Menu: array[0..CardMenuMax - 1] of TCardMenu;
    Rights: array[TCardRight] of string;   { 'none', якщо картка про право мовчить }
  end;

  TCardIcon = array[0..CardIconSize - 1] of string;

{ Розбирає й перевіряє картку. False: Err каже, що й на якому рядку. }
function CardParse(const Text: string; var Card: TCard; var Err: string): Boolean;
{ Єдина граматика ID пакета name-version-7hex для карток і Bazar.
  Тонка обгортка над vy_package_id.PackageIdValid: публічний API картки не змінюється. }
function CardPackageIdValid(const Id: string): Boolean;
{ Перетворює апаратний клас картки v1..v4 у рівень WsmCpuLevel (1..4). }
function CardHardwareLevelParse(const Value: string; var Level: Byte): Boolean;
function CardHardwareLevelName(Level: Byte): string;
{ Назва права в картці: screen, keyboard, clock, files, net. }
function CardRightName(R: TCardRight): string;
{ Значок: рівно 32 рядки по 32 символи, # чорне, . біле. }
function CardIconParse(const Text: string; var Icon: TCardIcon; var Err: string): Boolean;
{ Дозволене значення права (для діалогу "що просить програма"). }
function CardRightAllowed(R: TCardRight; const Value: string): Boolean;

implementation

const
  RightNames: array[TCardRight] of string = ('screen', 'keyboard', 'clock', 'files', 'net');

function CardRightName(R: TCardRight): string;
begin
  CardRightName := RightNames[R];
end;

function IsNoRight(const Value: string): Boolean;
begin
  IsNoRight := False;
  if Length(Value) <> 4 then
    Exit;
  IsNoRight := (Value[1] = 'n') and (Value[2] = 'o') and
    (Value[3] = 'n') and (Value[4] = 'e');
end;

function CardRightAllowed(R: TCardRight; const Value: string): Boolean;
begin
  if IsNoRight(Value) then
    Exit(True);
  case R of
    crScreen: CardRightAllowed := Value = 'own-window';
    crKeyboard: CardRightAllowed := Value = 'when-focused';
    crClock: CardRightAllowed := Value = 'read';
    crFiles: CardRightAllowed := (Value = 'own-folder') or (Value = 'ask');
    crNet: CardRightAllowed := Value = 'ask';
  end;
end;

function Trim(const S: string): string;
var
  A, B: LongInt;
begin
  A := 1;
  B := Length(S);
  while (A <= B) and (S[A] in [' ', #9]) do
    Inc(A);
  while (B >= A) and (S[B] in [' ', #9, #13]) do
    Dec(B);
  Trim := Copy(S, A, B - A + 1);
end;

function HasControl(const S: string): Boolean;
var
  I: LongInt;
begin
  HasControl := False;
  for I := 1 to Length(S) do
    if S[I] < ' ' then
      HasControl := True;
end;

{ Лише літери a-z, цифри та ._+- ; не з крапки; розумної довжини.
  Правило одне для картки й для ID пакета, тому тіло живе у vy_package_id. }
function SimpleName(const S: string; MaxLen: LongInt; Upper: Boolean): Boolean;
begin
  SimpleName := PackageSegmentValid(S, MaxLen, Upper);
end;

function FileName(const S: string): Boolean;
var
  I: LongInt;
begin
  FileName := (S <> '') and (Length(S) <= 63) and (S[1] <> '.') and (not HasControl(S));
  for I := 1 to Length(S) do
    if S[I] in ['/', '\', ':'] then
      FileName := False;
end;

function ParseUInt(const S: string; Max: LongInt; var V: LongInt): Boolean;
var
  I: LongInt;
begin
  ParseUInt := (S <> '') and (Length(S) <= 5);
  V := 0;
  if not ParseUInt then
    Exit;
  for I := 1 to Length(S) do
  begin
    if not (S[I] in ['0'..'9']) then
      Exit(False);
    V := V * 10 + (Ord(S[I]) - 48);
  end;
  ParseUInt := V <= Max;
end;

function ParseYesNo(const S: string; var V: Boolean): Boolean;
begin
  ParseYesNo := (S = 'yes') or (S = 'no');
  V := S = 'yes';
end;

{ "12x34": обидва числа в межах екрана 16..4096. }
function ParseSize(const S: string; var W, H: LongInt): Boolean;
var
  P: LongInt;
begin
  P := Pos('x', S);
  ParseSize := (P > 1) and ParseUInt(Copy(S, 1, P - 1), 4096, W) and ParseUInt(Copy(S, P + 1, 20), 4096, H) and
            (W >= 16) and (H >= 16);
end;

{ "текст|скорочення|команда": рівно три частини. }
function ParseItem(const S: string; var It: TCardItem): Boolean;
var
  P1, P2: LongInt;
begin
  ParseItem := False;
  It.Text := '';
  It.Hint := '';
  It.Command := '';
  It.Separator := False;
  if S = '-' then
  begin
    It.Separator := True;
    Exit(True);
  end;
  P1 := Pos('|', S);
  if P1 = 0 then
    Exit;
  P2 := Pos('|', Copy(S, P1 + 1, Length(S)));
  if P2 = 0 then
    Exit;
  P2 := P1 + P2;
  It.Text := Copy(S, 1, P1 - 1);
  It.Hint := Copy(S, P1 + 1, P2 - P1 - 1);
  It.Command := Copy(S, P2 + 1, Length(S));
  ParseItem := (It.Text <> '') and (Length(It.Text) <= 63) and (Length(It.Hint) <= 31) and
            (Pos('|', It.Command) = 0) and SimpleName(It.Command, 31, False) and (not HasControl(It.Text)) and
            (not HasControl(It.Hint));
end;

function ParseOpens(const S: string): Boolean;
var
  I, Start: LongInt;
  Part: string;
begin
  ParseOpens := True;
  if S = '' then
    Exit;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = ',') then
    begin
      Part := Copy(S, Start, I - Start);
      if (Part = '') or (Length(Part) > 16) or (not SimpleName(Part, 16, False)) or (Pos('.', Part) > 0) then
        Exit(False);
      Start := I + 1;
    end;
end;

{ "0.1" або "2": мажор.мінор, кожне 0..999; результат мажор*1000+мінор. }
function ParseSystem(const S: string; var V: LongInt): Boolean;
var
  I, PartLength, Major, Minor: LongInt;
  InMinor: Boolean;
  Digit: LongInt;
begin
  ParseSystem := False;
  V := 0;
  Major := 0;
  Minor := 0;
  PartLength := 0;
  InMinor := False;
  for I := 1 to Length(S) do
  begin
    if S[I] = '.' then
    begin
      if InMinor or (PartLength = 0) then
        Exit;
      InMinor := True;
      PartLength := 0;
    end
    else
    begin
      if (S[I] < '0') or (S[I] > '9') or (PartLength >= 5) then
        Exit;
      Inc(PartLength);
      Digit := Ord(S[I]) - 48;
      if InMinor then
      begin
        Minor := Minor * 10 + Digit;
        if Minor > 999 then
          Exit;
      end
      else
      begin
        Major := Major * 10 + Digit;
        if Major > 999 then
          Exit;
      end;
    end;
  end;
  if PartLength = 0 then
    Exit;
  V := Major * 1000 + Minor;
  ParseSystem := True;
end;

function Num(N: LongInt): string;
begin
  Str(N, Num);
end;

{ Розбір ключа "window.N.поле", "menu.N.title", "menu.N.item.M".
  Короткі фіксовані слова звіряємо за байтами, без рядкових сталих у пулі.
  Коди: 1 needs., 2 window., 3 menu., 4 title, 5 size, 6 resize,
  7 desk-icon, 8 item. }
function MatchKeyText(const S: string; Kind: LongInt): Boolean;
begin
  MatchKeyText := False;
  case Kind of
    1:
      begin
        if Length(S) <> 6 then Exit;
        MatchKeyText := (S[1] = 'n') and (S[2] = 'e') and (S[3] = 'e') and
          (S[4] = 'd') and (S[5] = 's') and (S[6] = '.');
      end;
    2:
      begin
        if Length(S) <> 7 then Exit;
        MatchKeyText := (S[1] = 'w') and (S[2] = 'i') and (S[3] = 'n') and
          (S[4] = 'd') and (S[5] = 'o') and (S[6] = 'w') and (S[7] = '.');
      end;
    3:
      begin
        if Length(S) <> 5 then Exit;
        MatchKeyText := (S[1] = 'm') and (S[2] = 'e') and (S[3] = 'n') and
          (S[4] = 'u') and (S[5] = '.');
      end;
    4:
      begin
        if Length(S) <> 5 then Exit;
        MatchKeyText := (S[1] = 't') and (S[2] = 'i') and (S[3] = 't') and
          (S[4] = 'l') and (S[5] = 'e');
      end;
    5:
      begin
        if Length(S) <> 4 then Exit;
        MatchKeyText := (S[1] = 's') and (S[2] = 'i') and (S[3] = 'z') and
          (S[4] = 'e');
      end;
    6:
      begin
        if Length(S) <> 6 then Exit;
        MatchKeyText := (S[1] = 'r') and (S[2] = 'e') and (S[3] = 's') and
          (S[4] = 'i') and (S[5] = 'z') and (S[6] = 'e');
      end;
    7:
      begin
        if Length(S) <> 9 then Exit;
        MatchKeyText := (S[1] = 'd') and (S[2] = 'e') and (S[3] = 's') and
          (S[4] = 'k') and (S[5] = '-') and (S[6] = 'i') and
          (S[7] = 'c') and (S[8] = 'o') and (S[9] = 'n');
      end;
    8:
      begin
        if Length(S) < 5 then Exit;
        MatchKeyText := (S[1] = 'i') and (S[2] = 't') and (S[3] = 'e') and
          (S[4] = 'm') and (S[5] = '.');
      end;
  end;
end;

function ClassifyKey(const Key: string; var N, M: LongInt): Byte;
var
  Rest, Part: string;
  P: LongInt;
begin
  ClassifyKey := 0;
  N := 0;
  M := 0;
  if MatchKeyText(Key, 1) then
  begin
    Part := Copy(Key, 7, Length(Key));
    if (Part <> '') and ((Length(Part) = 1) or (Part[1] <> '0')) and
       ParseUInt(Part, CardNeedMax, N) then
      ClassifyKey := 1;
  end
  else if MatchKeyText(Key, 2) then
  begin
    Rest := Copy(Key, 8, Length(Key));
    P := Pos('.', Rest);
    if (P = 0) or (not ParseUInt(Copy(Rest, 1, P - 1), 99, N)) then
      Exit;
    Part := Copy(Rest, P + 1, Length(Rest));
    if MatchKeyText(Part, 4) then
      ClassifyKey := 2
    else if MatchKeyText(Part, 5) then
      ClassifyKey := 3
    else if MatchKeyText(Part, 6) then
      ClassifyKey := 4
    else if MatchKeyText(Part, 7) then
      ClassifyKey := 5;
  end
  else if MatchKeyText(Key, 3) then
  begin
    Rest := Copy(Key, 6, Length(Key));
    P := Pos('.', Rest);
    if (P = 0) or (not ParseUInt(Copy(Rest, 1, P - 1), 99, N)) then
      Exit;
    Part := Copy(Rest, P + 1, Length(Rest));
    if MatchKeyText(Part, 4) then
      ClassifyKey := 6
    else if MatchKeyText(Part, 8) then
      if ParseUInt(Copy(Part, 6, Length(Part)), 99, M) then
        ClassifyKey := 7;
  end;
end;

{ Граматика ID пакета переїхала у vy_package_id; тут лишається ім'я, яким
  користується CardParse для needs.N, щоб не дублювати правило. }
function ValidInstallId(const Id: string): Boolean;
begin
  ValidInstallId := PackageIdValid(Id);
end;

function CardPackageIdValid(const Id: string): Boolean;
begin
  CardPackageIdValid := PackageIdValid(Id);
end;

function CardHardwareLevelParse(const Value: string; var Level: Byte): Boolean;
begin
  CardHardwareLevelParse := False;
  Level := 0;
  if Length(Value) <> 2 then
    Exit;
  if Value[1] <> 'v' then
    Exit;
  if not (Value[2] in ['1'..'4']) then
    Exit;
  Level := Ord(Value[2]) - Ord('0');
  CardHardwareLevelParse := True;
end;

function CardHardwareLevelName(Level: Byte): string;
begin
  if (Level < 1) or (Level > 4) then
    CardHardwareLevelName := 'невідомий'
  else
    CardHardwareLevelName := 'x86-64-v' + Chr(Ord('0') + Level);
end;

function CardParse(const Text: string; var Card: TCard; var Err: string): Boolean;
var
  Pos0, LineNo, I, J, EqPos, N, M: LongInt;
  Line, Key, Val: string;
  Seen: string;               { ключі, що вже були, через #1 }
  First: Boolean;
  R: TCardRight;
  Found: Boolean;
  WinHas: array[0..CardWinMax] of LongInt;   { біти: 1 title, 2 size }
  MenuTitleHas: array[0..CardMenuMax] of Boolean;
  ItemHas: array[0..CardMenuMax, 0..CardItemMax] of Boolean;
  NeedHas: array[0..CardNeedMax] of Boolean;
  W, H: LongInt;
  B: Boolean;
  It: TCardItem;
  Req: array[0..6] of string;
  K: Byte;

  procedure Fail(const Msg: string);
  begin
    Err := 'рядок ' + Num(LineNo) + ': ' + Msg;
  end;

begin
  CardParse := False;
  Err := '';
  Card.Id := ''; Card.Version := ''; Card.Title := ''; Card.Licence := ''; Card.Icon := '';
  Card.Run := ''; Card.Opens := ''; Card.System := -1; Card.WinCount := 0; Card.MenuCount := 0;
  Card.FormatVersion := 0; Card.NeedCount := 0; Card.HardwareLevel := 1;
  for R := Low(TCardRight) to High(TCardRight) do
    Card.Rights[R] := 'none';
  for I := 0 to CardWinMax do WinHas[I] := 0;
  for I := 0 to CardNeedMax do NeedHas[I] := False;
  for I := 0 to CardNeedMax - 1 do Card.Needs[I] := '';
  for I := 0 to CardMenuMax do
  begin
    MenuTitleHas[I] := False;
    for J := 0 to CardItemMax do ItemHas[I, J] := False;
  end;
  for I := 0 to CardWinMax - 1 do
  begin
    Card.Win[I].Title := ''; Card.Win[I].W := 0; Card.Win[I].H := 0;
    Card.Win[I].Resize := False; Card.Win[I].DeskIcon := False;
  end;
  for I := 0 to CardMenuMax - 1 do
  begin
    Card.Menu[I].Title := '';
    Card.Menu[I].Count := 0;
  end;

  Seen := #1;
  First := True;
  LineNo := 0;
  Pos0 := 1;
  while Pos0 <= Length(Text) + 1 do
  begin
    I := Pos0;
    while (I <= Length(Text)) and (Text[I] <> #10) do
      Inc(I);
    Line := Trim(Copy(Text, Pos0, I - Pos0));
    Pos0 := I + 1;
    Inc(LineNo);
    if (Line = '') or (Line[1] = '#') then
      Continue;
    EqPos := Pos('=', Line);
    if EqPos < 2 then
    begin
      Fail('очікувалось ключ=значення');
      Exit;
    end;
    Key := Trim(Copy(Line, 1, EqPos - 1));
    Val := Trim(Copy(Line, EqPos + 1, Length(Line)));
    if Pos(#1 + Key + #1, Seen) > 0 then
    begin
      Fail('ключ "' + Key + '" повторюється');
      Exit;
    end;
    Seen := Seen + Key + #1;
    if First then
    begin
      if (Key <> 'card') or ((Val <> '1') and (Val <> '2')) then
      begin
        Fail('перший ключ має бути card=1 або card=2');
        Exit;
      end;
      Card.FormatVersion := Ord(Val[1]) - Ord('0');
      First := False;
      Continue;
    end;
    if HasControl(Val) then
    begin
      Fail('керівні символи у значенні');
      Exit;
    end;

    if Key = 'id' then
    begin
      if not SimpleName(Val, 63, False) then begin Fail('id: малі літери, цифри та ._+-, не з крапки'); Exit; end;
      Card.Id := Val;
    end
    else if Key = 'version' then
    begin
      if not SimpleName(Val, 31, True) then begin Fail('version: літери, цифри та ._+-'); Exit; end;
      Card.Version := Val;
    end
    else if Key = 'title' then
    begin
      if (Val = '') or (Length(Val) > 63) then begin Fail('title: від 1 до 63 байтів'); Exit; end;
      Card.Title := Val;
    end
    else if Key = 'licence' then
    begin
      if (Val = '') or (Length(Val) > 63) or (Pos(' ', Val) > 0) then begin Fail('licence: ідентифікатор без пробілів'); Exit; end;
      Card.Licence := Val;
    end
    else if Key = 'system' then
    begin
      if not ParseSystem(Val, N) then begin Fail('system: "мажор.мінор", кожне 0..999'); Exit; end;
      Card.System := N;
    end
    else if Key = 'hw' then
    begin
      if Card.FormatVersion <> 2 then
      begin
        Fail('hw дозволено лише у card=2');
        Exit;
      end;
      if not CardHardwareLevelParse(Val, Card.HardwareLevel) then
      begin
        Fail('hw: очікується v1, v2, v3 або v4');
        Exit;
      end;
    end
    else if Key = 'icon' then
    begin
      if not FileName(Val) then begin Fail('icon: ім''я файла без шляху'); Exit; end;
      Card.Icon := Val;
    end
    else if Key = 'run' then
    begin
      if not FileName(Val) then begin Fail('run: ім''я файла без шляху'); Exit; end;
      Card.Run := Val;
    end
    else if Key = 'opens' then
    begin
      if not ParseOpens(Val) then begin Fail('opens: розширення через кому, малі літери й цифри'); Exit; end;
      Card.Opens := Val;
    end
    else if Copy(Key, 1, 7) = 'rights.' then
    begin
      Found := False;
      for R := Low(TCardRight) to High(TCardRight) do
        if Copy(Key, 8, Length(Key)) = RightNames[R] then
        begin
          Found := True;
          if not CardRightAllowed(R, Val) then
          begin
            Fail('право ' + RightNames[R] + ': недозволене значення "' + Val + '"');
            Exit;
          end;
          Card.Rights[R] := Val;
        end;
      if not Found then
      begin
        Fail('невідоме право "' + Key + '"');
        Exit;
      end;
    end
    else
    begin
      K := ClassifyKey(Key, N, M);
      if K = 0 then
      begin
        Fail('невідомий ключ "' + Key + '"');
        Exit;
      end;
      if K = 1 then
      begin
        if Card.FormatVersion <> 2 then
        begin
          Fail('needs.N дозволено лише у card=2');
          Exit;
        end;
        if (N < 1) or (N > CardNeedMax) then
        begin
          Fail('залежність: номер 1..' + Num(CardNeedMax));
          Exit;
        end;
        if not ValidInstallId(Val) then
        begin
          Fail('залежність: очікується точний ID ім''я-версія-7hex');
          Exit;
        end;
        { Різні індекси не можуть оголошувати ту саму залежність двічі. }
        for J := 1 to CardNeedMax do
          if NeedHas[J] and (Card.Needs[J - 1] = Val) then
          begin
            Fail('повтор залежності: ' + Val);
            Exit;
          end;
        Card.Needs[N - 1] := Val;
        NeedHas[N] := True;
      end
      else if K in [2, 3, 4, 5] then
      begin
        if (N < 1) or (N > CardWinMax) then begin Fail('вікно: номер 1..' + Num(CardWinMax)); Exit; end;
        case K of
          2:
            begin
              if (Val = '') or (Length(Val) > 63) then begin Fail('window.title: від 1 до 63 байтів'); Exit; end;
              Card.Win[N - 1].Title := Val;
              WinHas[N] := WinHas[N] or 1;
            end;
          3:
            begin
              if not ParseSize(Val, W, H) then begin Fail('window.size: ШИРИНАxВИСОТА, 16..4096'); Exit; end;
              Card.Win[N - 1].W := W;
              Card.Win[N - 1].H := H;
              WinHas[N] := WinHas[N] or 2;
            end;
          4:
            begin
              if not ParseYesNo(Val, B) then begin Fail('window.resize: yes або no'); Exit; end;
              Card.Win[N - 1].Resize := B;
            end;
          5:
            begin
              if not ParseYesNo(Val, B) then begin Fail('window.desk-icon: yes або no'); Exit; end;
              Card.Win[N - 1].DeskIcon := B;
            end;
        else
        end;
      end
      else
      begin
        if (N < 1) or (N > CardMenuMax) then begin Fail('меню: номер 1..' + Num(CardMenuMax)); Exit; end;
        if K = 6 then
        begin
          if (Val = '') or (Length(Val) > 31) then begin Fail('menu.title: від 1 до 31 байта'); Exit; end;
          Card.Menu[N - 1].Title := Val;
          MenuTitleHas[N] := True;
        end
        else
        begin
          if (M < 1) or (M > CardItemMax) then begin Fail('пункт меню: номер 1..' + Num(CardItemMax)); Exit; end;
          if not ParseItem(Val, It) then
          begin
            Fail('пункт меню: "текст|скорочення|команда" або "-"');
            Exit;
          end;
          Card.Menu[N - 1].Items[M - 1] := It;
          ItemHas[N, M] := True;
        end;
      end;
    end;
  end;

  if First then
  begin
    Err := 'порожня картка: потрібен card=1';
    Exit;
  end;

  Req[0] := Card.Id; Req[1] := Card.Version; Req[2] := Card.Title; Req[3] := Card.Licence; Req[4] := Card.Icon;
  if (Req[0] = '') or (Req[1] = '') or (Req[2] = '') or (Req[3] = '') or (Req[4] = '') or (Card.System < 0) then
  begin
    Err := 'бракує обов''язкових ключів: id, version, title, licence, system, icon';
    Exit;
  end;

  { залежності: нумерація 1..K без дір; card=1 не може їх містити }
  for I := 1 to CardNeedMax do
    if NeedHas[I] then
    begin
      if I <> Card.NeedCount + 1 then
      begin
        Err := 'залежності пронумеровані з дірою перед ' + Num(I);
        Exit;
      end;
      Inc(Card.NeedCount);
    end;

  { вікна: нумерація 1..K без дір, у кожного title і size }
  for I := 1 to CardWinMax do
    if WinHas[I] <> 0 then
    begin
      if WinHas[I] <> 3 then
      begin
        Err := 'вікно ' + Num(I) + ': потрібні title і size';
        Exit;
      end;
      if I <> Card.WinCount + 1 then
      begin
        Err := 'вікна пронумеровані з дірою перед ' + Num(I);
        Exit;
      end;
      Inc(Card.WinCount);
    end;
  for I := 1 to CardMenuMax do
  begin
    N := 0;
    for J := 1 to CardItemMax do
      if ItemHas[I, J] then
      begin
        if J <> N + 1 then
        begin
          Err := 'меню ' + Num(I) + ': пункти з дірою перед ' + Num(J);
          Exit;
        end;
        Inc(N);
      end;
    if (N > 0) and (not MenuTitleHas[I]) then
    begin
      Err := 'меню ' + Num(I) + ': є пункти, але нема title';
      Exit;
    end;
    if MenuTitleHas[I] then
    begin
      if I <> Card.MenuCount + 1 then
      begin
        Err := 'меню пронумеровані з дірою перед ' + Num(I);
        Exit;
      end;
      Inc(Card.MenuCount);
      Card.Menu[I - 1].Count := N;
    end;
  end;
  CardParse := True;
end;

function CardIconParse(const Text: string; var Icon: TCardIcon; var Err: string): Boolean;
var
  Pos0, I, Row: LongInt;
  Line: string;
begin
  CardIconParse := False;
  Err := '';
  for I := 0 to CardIconSize - 1 do
    Icon[I] := '';
  Row := 0;
  Pos0 := 1;
  while Pos0 <= Length(Text) do
  begin
    I := Pos0;
    while (I <= Length(Text)) and (Text[I] <> #10) do
      Inc(I);
    Line := Copy(Text, Pos0, I - Pos0);
    Pos0 := I + 1;
    if (Length(Line) > 0) and (Line[Length(Line)] = #13) then
      Delete(Line, Length(Line), 1);
    if Row >= CardIconSize then
    begin
      if Line <> '' then
      begin
        Err := 'у значку більше ' + Num(CardIconSize) + ' рядків';
        Exit;
      end;
      Continue;
    end;
    if Length(Line) <> CardIconSize then
    begin
      Err := 'рядок ' + Num(Row + 1) + ': має бути ' + Num(CardIconSize) + ' символів, є ' + Num(Length(Line));
      Exit;
    end;
    for I := 1 to CardIconSize do
      if not (Line[I] in ['#', '.']) then
      begin
        Err := 'рядок ' + Num(Row + 1) + ': лише # і .';
        Exit;
      end;
    Icon[Row] := Line;
    Inc(Row);
  end;
  if Row <> CardIconSize then
  begin
    Err := 'у значку ' + Num(Row) + ' рядків замість ' + Num(CardIconSize);
    Exit;
  end;
  CardIconParse := True;
end;

end.
