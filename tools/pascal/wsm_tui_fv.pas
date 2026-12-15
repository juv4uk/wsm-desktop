{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  wsm-tui, видання Free Vision: нативний псевдографічний frontend для
  попереднього перегляду встановлення лише для читання.

  Чому FV, а не власні ANSI-рядки: Free Vision володіє екраном, чергою подій
  і віджетами. Оператор отримує справжні вікна, список цілей і поле
  підтвердження замість рядків, які ми самі малюємо й сподіваємося на вирівнювання.
  У Unix потрібна Unicode-версія: українські підписи, стрілки та рамки мають
  пережити tty, тому юніти — UDrivers/UViews/UApp разом із cwstring.

  Ця програма НІЧОГО не встановлює. Вона перелічує цілі диски з sysfs,
  запитує режим завантаження, просить повторно ввести шлях диска та викликає
  сусідній read-only wsm-partition для типізованого плану. Вона ніколи не
  виконує sgdisk, mkfs, mount чи guix system init. APPLY лишається вимкненим
  центрально у backend-і WSM; цей frontend не може відкрити цю браму.
}
program wsm_tui_fv;

{$mode objfpc}{$H+}{$codepage UTF8}
{$ifdef unix}{$define fv_unicode}{$endif}

uses
  BaseUnix, Classes, SysUtils, Process, Objects,
  { Підтримується лише Unicode FV: однобайтові юніти Turbo Vision не
    передають українські підписи та символи рамок. }
  UDrivers, UViews, UMenus, UApp, UDialogs,
  cwstring,
  FVConsts;

const
  SysBlockDir = '/sys/block';
  PartitionBinary = 'wsm-partition';
  ApplyDisabled = 'APPLY вимкнено; диск не змінювався і WSM НЕ встановлено.';

type
  TCandidate = record
    Path: UnicodeString;
    SizeBytes: Int64;
    Removable: Boolean;
  end;

  TCandidateArray = array of TCandidate;
  TUnicodeLines = array of UnicodeString;

  TStage = (stDisk, stFirmware, stConfirm, stPlan);

  PWsmView = ^TWsmView;
  TWsmView = object(TView)
    Candidates: TCandidateArray;
    Stage: TStage;
    Selected: Integer;
    Firmware: UnicodeString;
    Typed: UnicodeString;
    PlanText: UnicodeString;
    PlanLines: TUnicodeLines;
    PlanOffset: Integer;
    Status: UnicodeString;
    constructor Init(var Bounds: TRect);
    procedure Draw; virtual;
    procedure HandleEvent(var Event: TEvent); virtual;
  private
    procedure SetStatus(const Text: UnicodeString);
    procedure MakePlan;
    procedure AddPlanLines;
  end;

  PWsmApp = ^TWsmApp;
  TWsmApp = object(TApplication)
    View: PWsmView;
    constructor Init;
    procedure HandleEvent(var Event: TEvent); virtual;
    procedure InitMenuBar; virtual;
    procedure InitStatusLine; virtual;
  end;

procedure AddLine(var Lines: TUnicodeLines; const Text: UnicodeString);
var
  N: Integer;
begin
  N := Length(Lines);
  SetLength(Lines, N + 1);
  Lines[N] := Text;
end;

function HumanSize(Bytes: Int64): UnicodeString;
begin
  if Bytes >= 1024 * 1024 * 1024 then
    Result := UnicodeString(FormatFloat('0', Bytes / (1024 * 1024 * 1024)) + ' GiB')
  else
    Result := UnicodeString(FormatFloat('0', Bytes / (1024 * 1024)) + ' MiB');
end;

function DiskLabel(const Disk: TCandidate): UnicodeString;
begin
  Result := Disk.Path + '  ' + HumanSize(Disk.SizeBytes);
  if Disk.Removable then
    Result := Result + ' (знімний)';
end;

function ReadTrimmed(const Path: string; out Value: string): Boolean;
var
  F: TextFile;
  Line: string;
begin
  Result := False;
  Value := '';
  if not FileExists(Path) then
    Exit;
  AssignFile(F, Path);
  {$I-}
  Reset(F);
  if IOResult <> 0 then
    Exit;
  if not EOF(F) then
  begin
    ReadLn(F, Line);
    Value := Trim(Line);
    Result := True;
  end;
  CloseFile(F);
  {$I+}
end;

function IsIgnoredDisk(const Name: string): Boolean;
const
  Prefixes: array[0..5] of string =
    ('loop', 'ram', 'zram', 'sr', 'dm-', 'md');
var
  I: Integer;
begin
  Result := False;
  for I := Low(Prefixes) to High(Prefixes) do
    if Pos(Prefixes[I], Name) = 1 then
      Exit(True);
end;

function ListDisks(const Root: string): TCandidateArray;
var
  Info: TSearchRec;
  Entry, SectorsText, RemovableText: string;
  Sectors: Int64;
  N, I, J: Integer;
  Tmp: TCandidate;
begin
  Result := nil;
  SetLength(Result, 0);
  if FindFirst(Root + '/*', faAnyFile, Info) <> 0 then
    Exit;
  try
    repeat
      Entry := Root + '/' + Info.Name;
      if (Info.Name = '.') or (Info.Name = '..') then
        Continue;
      if IsIgnoredDisk(Info.Name) then
        Continue;
      if not ReadTrimmed(Entry + '/size', SectorsText) then
        Continue;
      if not TryStrToInt64(SectorsText, Sectors) then
        Continue;
      if (Sectors <= 0) or (Sectors > High(Int64) div 512) then
        Continue;
      N := Length(Result);
      SetLength(Result, N + 1);
      Result[N].Path := UnicodeString('/dev/' + Info.Name);
      Result[N].SizeBytes := Sectors * 512;
      Result[N].Removable := ReadTrimmed(Entry + '/removable', RemovableText)
        and (RemovableText = '1');
    until FindNext(Info) <> 0;
  finally
    FindClose(Info);
  end;
  { FindFirst не обіцяє порядку; Python-еквівалент сортує кандидатів за назвою. }
  for I := 1 to High(Result) do
  begin
    Tmp := Result[I];
    J := I;
    while (J > 0) and (Result[J - 1].Path > Tmp.Path) do
    begin
      Result[J] := Result[J - 1];
      Dec(J);
    end;
    Result[J] := Tmp;
  end;
end;

function SiblingBinary(const Name: string): string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFileDir(ParamStr(0))) + Name;
end;

function RunPartition(const Disk: TCandidate; const Mode: UnicodeString;
                      out Text: UnicodeString; out Code: Integer): Boolean;
var
  Proc: TProcess;
  Raw: AnsiString;
  Count: Integer;
  Ch: Char;
begin
  Result := False;
  Text := '';
  Code := -1;
  if not FileExists(SiblingBinary(PartitionBinary)) then
  begin
    Text := 'Не знайдено сусідній бінарник ' + UnicodeString(PartitionBinary) + '.';
    Exit;
  end;

  Proc := TProcess.Create(nil);
  try
    Proc.Executable := SiblingBinary(PartitionBinary);
    Proc.Parameters.Add('--disk');
    Proc.Parameters.Add(string(Disk.Path));
    Proc.Parameters.Add('--size');
    Proc.Parameters.Add(IntToStr(Disk.SizeBytes));
    Proc.Parameters.Add('--firmware');
    Proc.Parameters.Add(string(Mode));
    Proc.Parameters.Add('--ack');
    Proc.Parameters.Add(string(Disk.Path));
    { poStderrToOutPut у FPC 3.3.1 ламає Output.Seek на каналі.
      Тому читаємо блокувальними read замість Size/Position. }
    Proc.Options := Proc.Options + [poUsePipes, poStderrToOutPut];
    Proc.Execute;
    Raw := '';
    while True do
    begin
      Count := Proc.Output.Read(Ch, 1);
      if Count <= 0 then
        Break;
      Raw := Raw + Ch;
      if Length(Raw) > 8 * 1024 * 1024 then
        Break;
    end;
    while Proc.Running do
      ;
    while Proc.Output.Read(Ch, 1) > 0 do
      Raw := Raw + Ch;
    Code := Proc.ExitStatus;
    Text := UTF8Decode(Raw);
    Result := Code = 0;
  finally
    Proc.Free;
  end;
end;

procedure QuitApp;
begin
  { cmQuit проходить через чергу застосунку не завжди: FV спершу віддає
    подію активному view. Тут ми явно завершуємо застосунок і повертаємо tty. }
  if Application <> nil then
    Application^.Done;
  Halt(0);
end;

constructor TWsmView.Init(var Bounds: TRect);
begin
  inherited Init(Bounds);
  Options := Options or ofSelectable;
  GrowMode := gfGrowHiX + gfGrowHiY;
  EventMask := $FFFF;
  Candidates := ListDisks(SysBlockDir);
  Stage := stDisk;
  Selected := 0;
  Firmware := 'uefi';
  Typed := '';
  PlanText := '';
  SetLength(PlanLines, 0);
  PlanOffset := 0;
  Status := '';
end;

procedure TWsmView.SetStatus(const Text: UnicodeString);
begin
  Status := Text;
  DrawView;
end;

procedure TWsmView.AddPlanLines;
var
  I, First, Last: Integer;
  S: UnicodeString;
begin
  SetLength(PlanLines, 0);
  S := '';
  I := 1;
  while I <= Length(PlanText) do
  begin
    if (PlanText[I] = #13) or (PlanText[I] = #10) then
    begin
      AddLine(PlanLines, S);
      S := '';
      if (PlanText[I] = #13) and (I < Length(PlanText))
         and (PlanText[I + 1] = #10) then
        Inc(I);
    end
    else
      S := S + PlanText[I];
    Inc(I);
  end;
  if S <> '' then
    AddLine(PlanLines, S);
  PlanOffset := 0;
  First := 0;
  if Length(PlanLines) > 0 then
    First := High(PlanLines);
  Last := 0;
  if First > 0 then
    Last := First;
  if PlanOffset > Last then
    PlanOffset := Last;
end;

procedure TWsmView.MakePlan;
var
  Code: Integer;
begin
  if Selected < 0 then
    Exit;
  if Selected >= Length(Candidates) then
    Exit;
  if not RunPartition(Candidates[Selected], Firmware, PlanText, Code) then
  begin
    SetStatus('Не вдалося підготувати план (код ' + UnicodeString(IntToStr(Code)) + '). '
      + ApplyDisabled);
    Exit;
  end;
  AddPlanLines;
  Stage := stPlan;
  SetStatus(ApplyDisabled);
end;

procedure TWsmView.Draw;
var
  B: TDrawBuffer;
  Lines: TUnicodeLines;
  Title: UnicodeString;
  Y, I: Integer;
  Color: Byte;
begin
  Color := GetColor(1);
  MoveChar(B, ' ', Color, Size.X);
  for Y := 0 to Size.Y - 1 do
    WriteLine(0, Y, Size.X, 1, B);

  SetLength(Lines, 0);
  case Stage of
    stDisk:
      begin
        Title := 'WSM • вибір диска';
        if Length(Candidates) = 0 then
          AddLine(Lines, 'Дисків для планування не знайдено. Перевірте lsblk.')
        else
        begin
          AddLine(Lines, 'Оберіть диск. Стрілки або o/л — вибір; Enter — далі; q/й — вихід.');
          AddLine(Lines, '');
          for I := 0 to High(Candidates) do
          begin
            if I = Selected then
              AddLine(Lines, '> ' + DiskLabel(Candidates[I]))
            else
              AddLine(Lines, '  ' + DiskLabel(Candidates[I]));
          end;
        end;
      end;
    stFirmware:
      begin
        Title := 'WSM • режим завантаження';
        AddLine(Lines, 'Диск: ' + Candidates[Selected].Path);
        AddLine(Lines, '');
        if Firmware = 'uefi' then
          AddLine(Lines, '  [1] UEFI  <-')
        else
          AddLine(Lines, '  [1] UEFI');
        if Firmware = 'bios' then
          AddLine(Lines, '  [2] BIOS  <-')
        else
          AddLine(Lines, '  [2] BIOS');
        AddLine(Lines, '');
        AddLine(Lines, '1/2 або стрілки — змінити; Enter — далі; q/й — вихід.');
      end;
    stConfirm:
      begin
        Title := 'WSM • підтвердження цілі';
        AddLine(Lines, 'Ціль: ' + Candidates[Selected].Path
          + ' (' + HumanSize(Candidates[Selected].SizeBytes) + ').');
        AddLine(Lines, 'Диск не змінюватиметься.');
        AddLine(Lines, '');
        AddLine(Lines, 'Введіть шлях диска ще раз; Esc — скасувати.');
        AddLine(Lines, '');
        AddLine(Lines, '  > ' + Typed + '_');
      end;
    stPlan:
      begin
        Title := 'WSM • план лише для читання';
        AddLine(Lines, 'Ціль: ' + Candidates[Selected].Path
          + ' / ' + Firmware);
        AddLine(Lines, '');
        Y := PlanOffset;
        while (Y <= High(PlanLines)) and (Length(Lines) < Size.Y - 5) do
        begin
          AddLine(Lines, Copy(PlanLines[Y], 1, Size.X - 4));
          Inc(Y);
        end;
      end;
  end;

  if Length(Lines) = 0 then
    AddLine(Lines, '');
  if Status <> '' then
    AddLine(Lines, '');

  AddLine(Lines, '─' + Title);
  Color := GetColor(2);
  MoveChar(B, ' ', GetColor(1), Size.X);
  MoveStr(B, Lines[0], Color);
  WriteLine(1, 0, Size.X - 2, 1, B);

  Color := GetColor(2);
  Y := 2;
  for I := 1 to High(Lines) do
  begin
    if Y >= Size.Y - 1 then
      Break;
    MoveChar(B, ' ', GetColor(1), Size.X);
    MoveStr(B, Copy(Lines[I], 1, Size.X - 2), Color);
    WriteLine(1, Y, Size.X - 2, 1, B);
    Inc(Y);
  end;

  if Status <> '' then
  begin
    MoveChar(B, ' ', GetColor(1), Size.X);
    MoveStr(B, Copy(Status, 1, Size.X - 2), Color);
    WriteLine(1, Size.Y - 1, Size.X - 2, 1, B);
  end;
end;

procedure TWsmView.HandleEvent(var Event: TEvent);
var
  Key: UnicodeString;
  Command: UnicodeString;
begin
  inherited HandleEvent(Event);
  if Event.What <> evKeyDown then
    Exit;

  Command := '';
  case Event.KeyCode of
    kbUp: Command := 'up';
    kbDown: Command := 'down';
    kbEnter: Command := 'enter';
    kbBack: Command := 'back';
    kbEsc: Command := 'esc';
    kbAltX: QuitApp;
  end;
  if Command = '' then
  begin
    Key := UnicodeString(Event.UnicodeChar);
    if (Key = #13) or (Key = #10) then
      Command := 'enter'
    else if Key = #8 then
      Command := 'back'
    else if Key = #27 then
      Command := 'esc'
    else if ((Key = 'q') or (Key = 'й')) and (Stage <> stConfirm) then
    begin
      SetStatus('Вихід…');
      QuitApp;
    end
    else if (Key = 'j') or (Key = 'о') then
      Command := 'down'
    else if (Key = 'k') or (Key = 'л') then
      Command := 'up';
  end;

  if (Stage = stConfirm) and (Command = '') and (Key <> '') then
    if (Key[1] >= ' ') and (Key[1] < #127) then
      Typed := Typed + Key;

  if Stage = stDisk then
  begin
    if Length(Candidates) > 0 then
    begin
      if Command = 'up' then
        Selected := (Selected - 1 + Length(Candidates)) mod Length(Candidates)
      else if Command = 'down' then
        Selected := (Selected + 1) mod Length(Candidates)
      else if Command = 'enter' then
        Stage := stFirmware;
    end;
  end
  else if Stage = stFirmware then
  begin
    if (Key = '1') or (Command = 'up') then
      Firmware := 'uefi'
    else if (Key = '2') or (Command = 'down') then
      Firmware := 'bios'
    else if Command = 'enter' then
      Stage := stConfirm;
  end
  else if Stage = stConfirm then
  begin
    if Command = 'back' then
      SetLength(Typed, Length(Typed) - 1)
    else if Command = 'esc' then
      Stage := stDisk
    else if Command = 'enter' then
    begin
      if Typed = Candidates[Selected].Path then
        MakePlan
      else
        SetStatus('Шлях не збігається. Нічого не виконано.');
    end;
  end
  else if Stage = stPlan then
  begin
    if Command = 'up' then
    begin
      if PlanOffset > 0 then
        Dec(PlanOffset);
    end
    else if Command = 'down' then
    begin
      if PlanOffset < High(PlanLines) then
        Inc(PlanOffset);
    end
    else if Command = 'esc' then
      Stage := stDisk;
  end;

  DrawView;
  ClearEvent(Event);
end;

constructor TWsmApp.Init;
var
  R, ViewRect: TRect;
  MainWindow: PWindow;
begin
  inherited Init;
  GetExtent(R);
  R.Grow(-3, -3);
  MainWindow := New(PWindow, Init(R, 'WSM — інсталятор (FV, preview)', wnNoNumber));
  ViewRect.Assign(1, 1, MainWindow^.Size.X - 1, MainWindow^.Size.Y - 1);
  View := New(PWsmView, Init(ViewRect));
  MainWindow^.Insert(View);
  DeskTop^.Insert(MainWindow);
end;

procedure TWsmApp.HandleEvent(var Event: TEvent);
begin
  { Меню Alt+X надсилає cmQuit у чергу застосунку. Перехоплюємо тут,
    бо базовий TApplication не завжди завершує цей frontend сам. }
  if (Event.What = evCommand) and (Event.Command = cmQuit) then
    QuitApp;
  inherited HandleEvent(Event);
end;

procedure TWsmApp.InitMenuBar;
var
  R: TRect;
begin
  GetExtent(R);
  R.B.Y := R.A.Y + 1;
  MenuBar := New(PMenuBar, Init(R, NewMenu(
    NewSubMenu('~Ф~айл', hcNoContext, NewMenu(
      NewItem('~В~ихід', 'q/й', kbNoKey, cmQuit, hcNoContext, nil)
    ), nil)
  )));
end;

procedure TWsmApp.InitStatusLine;
var
  R: TRect;
begin
  GetExtent(R);
  R.A.Y := R.B.Y - 1;
  New(StatusLine, Init(R,
    NewStatusDef(0, $FFFF,
      NewStatusKey('~q/й~ Вихід', kbNoKey, cmQuit, nil),
      nil
    )
  ));
end;

var
  App: TWsmApp;

{ Самотест чистих функцій: без терміналу, без диска. }
function RunSelfTest: LongInt;
var
  Fails: LongInt;

  procedure Check(const Cond: Boolean; const What: string);
  begin
    if not Cond then
    begin
      Inc(Fails);
      WriteLn('FAIL ', What);
    end;
  end;

begin
  Fails := 0;
  Check(HumanSize(0) = '0 MiB', 'нуль байтів → 0 MiB');
  Check(HumanSize(1024 * 1024) = '1 MiB', '1 MiB → 1 MiB');
  Check(HumanSize(512 * 1024 * 1024) = '512 MiB', '512 MiB → 512 MiB');
  Check(HumanSize(1024 * 1024 * 1024) = '1 GiB', '1 GiB → 1 GiB');
  Check(HumanSize(2 * 1024 * 1024 * 1024) = '2 GiB', '2 GiB → 2 GiB');
  Check(Pos('GiB', HumanSize(3 * 1024 * 1024 * 1024)) > 0, '3 GiB має одиницю GiB');
  Check(Pos('MiB', HumanSize(7 * 1024 * 1024)) > 0, '7 MiB має одиницю MiB');
  WriteLn('wsm_tui_fv selftest: ', Fails, ' збоїв');
  if Fails = 0 then
    WriteLn('усі перевірки пройдено');
  Result := Fails;
end;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTest);
  App.Init;
  App.Run;
  App.Done;
end.
