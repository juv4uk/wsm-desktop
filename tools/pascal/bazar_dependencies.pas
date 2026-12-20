{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  Перевірка точних залежностей Bazar. Пакетний ID є ключем у сховищі;
  жодного пошуку сумісної версії чи підстановки за назвою немає.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
unit bazar_dependencies;

interface

{ Перевіряє граф залежностей пакета.
  PackageDir може бути staging-каталогом майбутнього пакета; PackageId - його
  остаточний ім'я-версія-7hex ID. Root містить уже встановлені пакети.
  False супроводжується одним із Missing, Cycle або Problem. }
function DependencyStatus(const PackageDir, PackageId, Root: string;
  out Missing, Cycle, Problem: string): Boolean;
{ Те саме, але кожна картка в графі мусить бути сумісна з апаратним класом CPU.
  CpuLevel - TWsmCpuInfo.Level: 1..4. Застосовується і до кореня, і до кожної needs.N. }
function DependencyStatusForCpuLevel(const PackageDir, PackageId, Root: string;
  CpuLevel: Byte; out Missing, Cycle, Problem: string): Boolean;
{ True means the scan completed; Dependents lists exact installed IDs that
  refer to PackageId. A damaged/unreadable store returns False and Problem. }
function FindInstalledDependents(const PackageId, Root: string;
  out Dependents, Problem: string): Boolean;
{ Читає файл метаданих або значок цілком. False, якщо шляху немає;
  виняток, якщо це не звичайний файл або він понад 1 MiB. }
function ReadWhole(const Path: string; out Text: string): Boolean;

implementation

uses
  SysUtils, Classes, bazar_nar, bazar_sha256, vy_card;

const
  DependencyNodeMax = 4096;
  DependencyDepthMax = 512;

function PackageNarHash(const Dir: string): string;
begin
  if IsLink(Dir) or not DirectoryExists(Dir) then
    raise ENar.Create('шлях залежності не є звичайним каталогом: ' + Dir);
  Result := NarHash(Dir);
end;

function ReadWhole(const Path: string; out Text: string): Boolean;
var
  F: TFileStream;
begin
  Text := '';
  { lstat distinguishes a missing path from a FIFO/device/symlink. Never
    open a special node as metadata: opening a FIFO can block indefinitely. }
  Result := PathExistsNoFollow(Path);
  if not Result then
    Exit;
  if not IsRegularFile(Path) then
    raise ENar.Create('файл метаданих або значок залежності не є звичайним файлом: ' + Path);
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    if F.Size > (1024 * 1024) then
      raise ENar.Create('картка залежності завелика (понад 1 MiB): ' + Path);
    SetLength(Text, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Text[1], F.Size);
  finally
    F.Free;
  end;
end;

{ Перевіряємо залежність так само строго, як пакет на вході install/check:
  картка, її значок і оголошена програма мають існувати та бути звичайними файлами. }
function ValidatePackageCard(const Dir, Id: string; out Card: TCard;
  out Problem: string): Boolean;
var
  CardPath, IconPath, RunPath, Text, Err: string;
  Icon: TCardIcon;
begin
  Result := False;
  Problem := '';
  CardPath := IncludeTrailingPathDelimiter(Dir) + 'package.card';
  if IsLink(CardPath) or not ReadWhole(CardPath, Text) then
  begin
    Problem := 'немає звичайної package.card: ' + Id;
    Exit;
  end;
  if not CardParse(Text, Card, Err) then
  begin
    Problem := 'недійсна картка залежності ' + Id + ': ' + Err;
    Exit;
  end;
  if Card.Id + '-' + Card.Version <> Copy(Id, 1, Length(Id) - 8) then
  begin
    Problem := 'ID картки не збігається з ID пакета ' + Id;
    Exit;
  end;

  IconPath := IncludeTrailingPathDelimiter(Dir) + Card.Icon;
  if IsLink(IconPath) then
  begin
    Problem := 'значок залежності є символьним посиланням: ' + Card.Icon + ' у ' + Id;
    Exit;
  end;
  { lstat distinguishes a missing icon from a present special node.
    Neither case may be opened: a FIFO can block indefinitely. }
  if not PathExistsNoFollow(IconPath) then
  begin
    Problem := 'немає звичайного файла значка ' + Card.Icon + ' у залежності ' + Id;
    Exit;
  end;
  if not IsRegularFile(IconPath) then
  begin
    Problem := 'файл значка залежності не є звичайним файлом: ' + Card.Icon + ' у ' + Id;
    Exit;
  end;
  if not ReadWhole(IconPath, Text) then
  begin
    Problem := 'немає звичайного файла значка ' + Card.Icon + ' у залежності ' + Id;
    Exit;
  end;
  if not CardIconParse(Text, Icon, Err) then
  begin
    Problem := 'недійсний значок залежності ' + Id + ': ' + Err;
    Exit;
  end;

  if Card.Run <> '' then
  begin
    RunPath := IncludeTrailingPathDelimiter(Dir) + Card.Run;
    if not IsRegularFile(RunPath) then
    begin
      Problem := 'немає звичайної програми ' + Card.Run + ' у залежності ' + Id;
      Exit;
    end;
  end;
  Result := True;
end;


function DependencyStatusForCpuLevel(const PackageDir, PackageId, Root: string;
  CpuLevel: Byte; out Missing, Cycle, Problem: string): Boolean;
var
  Stack, Visited, MissingList: TStringList;
  RootPath: string;

  function CyclePath(const Id: string): string;
  var
    I: Integer;
  begin
    Result := '';
    for I := 0 to Stack.Count - 1 do
    begin
      if Result <> '' then
        Result := Result + ' -> ';
      Result := Result + Stack[I];
    end;
    if Result <> '' then
      Result := Result + ' -> ';
    Result := Result + Id;
  end;

  procedure Visit(const Id, Dir: string; VerifyContentId: Boolean);
  var
    CardPath, Text, Err, DepDir, ActualHash: string;
    Card: TCard;
    I, StackIndex: Integer;
  begin
    if (Cycle <> '') or (Problem <> '') then
      Exit;
    if not CardPackageIdValid(Id) then
    begin
      Problem := 'некоректний ID пакета у графі: ' + Id;
      Exit;
    end;

    StackIndex := Stack.IndexOf(Id);
    if StackIndex >= 0 then
    begin
      Cycle := CyclePath(Id);
      Exit;
    end;
    if Visited.IndexOf(Id) >= 0 then
      Exit;
    if Stack.Count >= DependencyDepthMax then
    begin
      Problem := 'перевищено глибину графа залежностей (' +
        IntToStr(DependencyDepthMax) + ')';
      Exit;
    end;
    if Visited.Count >= DependencyNodeMax then
    begin
      Problem := 'граф залежностей завеликий (понад ' +
        IntToStr(DependencyNodeMax) + ' пакетів)';
      Exit;
    end;
    if IsLink(Dir) or not DirectoryExists(Dir) then
    begin
      if MissingList.IndexOf(Id) < 0 then
        MissingList.Add(Id);
      Exit;
    end;

    Stack.Add(Id);
    try
      CardPath := IncludeTrailingPathDelimiter(Dir) + 'package.card';
      if PathExistsNoFollow(CardPath) then
      begin
        try
          if not ValidatePackageCard(Dir, Id, Card, Problem) then
            Exit;
        except
          on E: Exception do
          begin
            Problem := 'помилка перевірки картки ' + Id + ': ' + E.Message;
            Exit;
          end;
        end;
        if (CpuLevel < 1) or (CpuLevel > 4) then
        begin
          Problem := 'рівень CPU має бути в межах x86-64-v1..v4';
          Exit;
        end;
        if Card.HardwareLevel > CpuLevel then
        begin
          Problem := 'пакет ' + Id + ' потребує ' +
            CardHardwareLevelName(Card.HardwareLevel) + ', машина має лише ' +
            CardHardwareLevelName(CpuLevel);
          Exit;
        end;
        for I := 0 to Card.NeedCount - 1 do
        begin
          DepDir := RootPath + Card.Needs[I];
          Visit(Card.Needs[I], DepDir, True);
          if (Cycle <> '') or (Problem <> '') then
            Exit;
        end;
      end;
    finally
      Stack.Delete(Stack.Count - 1);
    end;

    { Залежність є точною лише тоді, коли її вміст дає той самий 7-hex ID. }
    { Кореневий пакет окремо перевіряє bazar install; тут перевіряємо кожну needs-ціль. }
    if VerifyContentId then
    begin
      if (Length(Id) <= 8) or (Id[Length(Id) - 7] <> '-') then
        Problem := 'некоректний ID залежності: ' + Id
      else
      begin
        try
          ActualHash := PackageNarHash(Dir);
          if Copy(ActualHash, 1, 7) <> Copy(Id, Length(Id) - 6, 7) then
            Problem := 'хеш вмісту залежності не збігається з ID ' + Id;
        except
          on E: Exception do
            Problem := 'не вдалося перевірити вміст залежності ' + Id + ': ' + E.Message;
        end;
      end;
    end;
    if Problem <> '' then
      Exit;
    if Visited.IndexOf(Id) < 0 then
      Visited.Add(Id);
  end;

var
  I: Integer;
begin
  Missing := '';
  Cycle := '';
  Problem := '';
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    Problem := 'рівень CPU має бути в межах x86-64-v1..v4';
    Exit(False);
  end;
  if not CardPackageIdValid(PackageId) then
  begin
    Problem := 'некоректний ID пакета: ' + PackageId;
    Exit(False);
  end;
  Stack := TStringList.Create;
  Visited := TStringList.Create;
  MissingList := TStringList.Create;
  try
    Stack.CaseSensitive := True;
    Visited.CaseSensitive := True;
    MissingList.CaseSensitive := True;
    RootPath := IncludeTrailingPathDelimiter(ExpandFileName(Root));
    Visit(PackageId, ExpandFileName(PackageDir), False);
    for I := 0 to MissingList.Count - 1 do
    begin
      if Missing <> '' then
        Missing := Missing + ', ';
      Missing := Missing + MissingList[I];
    end;
    Result := (Missing = '') and (Cycle = '') and (Problem = '');
  finally
    MissingList.Free;
    Visited.Free;
    Stack.Free;
  end;
end;

{ Сумісний інтерфейс для команд, яким потрібна лише цілісність графа.
  Рівень v4 не відсікає жоден допустимий пакет; install передає фактичний CPU. }
function DependencyStatus(const PackageDir, PackageId, Root: string;
  out Missing, Cycle, Problem: string): Boolean;
begin
  Result := DependencyStatusForCpuLevel(PackageDir, PackageId, Root, 4,
    Missing, Cycle, Problem);
end;

{ Зворотна перевірка для безпечного видалення.
  Не дозволяємо прибрати пакет, на який посилається картка іншого встановленого
  пакета. Невідому або пошкоджену картку трактуємо як блокування: видалення
  має бути безпечним навіть тоді, коли сховище пошкоджене. }
function FindInstalledDependents(const PackageId, Root: string;
  out Dependents, Problem: string): Boolean;
var
  RootPath, PackageDir, CardPath, Text, Err, Identity, ActualHash: string;
  SR: TSearchRec;
  Card: TCard;
  I: Integer;
  DependentsList: TStringList;
begin
  Dependents := '';
  Problem := '';
  Result := False;
  if not CardPackageIdValid(PackageId) then
  begin
    Problem := 'некоректний ID пакета: ' + PackageId;
    Exit;
  end;
  RootPath := IncludeTrailingPathDelimiter(ExpandFileName(Root));
  if not DirectoryExists(ExcludeTrailingPathDelimiter(RootPath)) then
  begin
    Problem := 'корінь сховища не існує: ' + Root;
    Exit;
  end;

  DependentsList := TStringList.Create;
  try
    DependentsList.CaseSensitive := True;
    if FindFirst(RootPath + '*', faAnyFile, SR) <> 0 then
    begin
      Problem := 'не вдалося перелічити сховище: ' + RootPath;
      Exit;
    end;
    try
      repeat
        if (SR.Name = '.') or (SR.Name = '..') or
           ((SR.Name <> '') and (SR.Name[1] = '.')) then
          Continue;
        PackageDir := RootPath + SR.Name;
        { Symlink-и треба виявляти до faDirectory: на Unix посилання на теку
          може мати лише faSymLink інакше його можна було б тихо пропустити. }
        if IsLink(PackageDir) then
        begin
          Problem := 'запис сховища є символьним посиланням: ' + SR.Name;
          Exit;
        end;
        if (SR.Attr and faDirectory) = 0 then
          Continue;
        if not CardPackageIdValid(SR.Name) then
        begin
          Problem := 'ID каталогу пакета має неправильний формат: ' + SR.Name;
          Exit;
        end;

        { Спершу перевіряємо каталог як об'єкт сховища - навіть якщо package.card
          видалили, це не повинно перетворювати пошкоджений пакет на "старий без картки". }
        if (Length(SR.Name) <= 8) or
           (SR.Name[Length(SR.Name) - 7] <> '-') then
        begin
          Problem := 'ID каталогу пакета має неправильний формат: ' + SR.Name;
          Exit;
        end;
        Identity := Copy(SR.Name, 1, Length(SR.Name) - 8);
        for I := Length(SR.Name) - 6 to Length(SR.Name) do
          if not (SR.Name[I] in ['0'..'9', 'a'..'f']) then
          begin
            Problem := 'ID каталогу має некоректний SHA-256 префікс: ' + SR.Name;
            Exit;
          end;

        { Не довіряємо ні наявній, ні відсутній картці, доки NAR не підтвердить ID. }
        try
          ActualHash := PackageNarHash(PackageDir);
        except
          on E: Exception do
          begin
            Problem := 'не вдалося перевірити вміст пакета ' + SR.Name + ': ' + E.Message;
            Exit;
          end;
        end;
        if Copy(ActualHash, 1, 7) <> Copy(SR.Name, Length(SR.Name) - 6, 7) then
        begin
          Problem := 'хеш вмісту пакета не збігається з ID ' + SR.Name;
          Exit;
        end;

        CardPath := IncludeTrailingPathDelimiter(PackageDir) + 'package.card';
        if not PathExistsNoFollow(CardPath) then
          Continue; { старий пакет без картки: ID і NAR уже перевірено вище }

        try
          if not ValidatePackageCard(PackageDir, SR.Name, Card, Problem) then
            Exit;
        except
          on E: Exception do
          begin
            Problem := 'помилка перевірки package.card у ' + SR.Name + ': ' + E.Message;
            Exit;
          end;
        end;

        if Card.Id + '-' + Card.Version <> Identity then
        begin
          Problem := 'ID картки не збігається з ID пакета ' + SR.Name;
          Exit;
        end;

        for I := 0 to Card.NeedCount - 1 do
          if (Card.Needs[I] = PackageId) and
             (DependentsList.IndexOf(SR.Name) < 0) then
            DependentsList.Add(SR.Name);
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;

    for I := 0 to DependentsList.Count - 1 do
    begin
      if Dependents <> '' then
        Dependents := Dependents + ', ';
      Dependents := Dependents + DependentsList[I];
    end;
    Result := True;
  finally
    DependentsList.Free;
  end;
end;

end.
