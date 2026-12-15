{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Перевірка точних залежностей Bazar. Пакетний ID є ключем у сховищі;
  жодного пошуку сумісної версії чи підстановки за назвою немає.
}
{$mode objfpc}{$H+}
unit bazar_dependencies;

interface

{ Перевіряє граф залежностей пакета.
  PackageDir може бути staging-каталогом майбутнього пакета; PackageId — його
  остаточний ім'я-версія-7hex ID. Root містить уже встановлені пакети.
  False супроводжується одним із Missing, Cycle або Problem. }
function DependencyStatus(const PackageDir, PackageId, Root: string;
  out Missing, Cycle, Problem: string): Boolean;

implementation

uses
  SysUtils, Classes, bazar_nar, bazar_sha256, vy_card;

const
  DependencyNodeMax = 4096;
  DependencyDepthMax = 512;

function PackageNarHash(const Dir: string): string;
var
  M: TMemoryStream;
begin
  if IsLink(Dir) or not DirectoryExists(Dir) then
    raise ENar.Create('шлях залежності не є звичайним каталогом: ' + Dir);
  M := TMemoryStream.Create;
  try
    NarPack(Dir, M);
    M.Position := 0;
    Result := Sha256Stream(M);
  finally
    M.Free;
  end;
end;

function ReadWhole(const Path: string; out Text: string): Boolean;
var
  F: TFileStream;
begin
  Text := '';
  Result := FileExists(Path);
  if not Result then
    Exit;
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

function DependencyStatus(const PackageDir, PackageId, Root: string;
  out Missing, Cycle, Problem: string): Boolean;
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
      if FileExists(CardPath) or IsLink(CardPath) or DirectoryExists(CardPath) then
      begin
        if IsLink(CardPath) or not FileExists(CardPath) then
        begin
          Problem := 'картка залежності не є звичайним файлом: ' + Id;
          Exit;
        end;
        try
          if not ReadWhole(CardPath, Text) then
          begin
            Problem := 'не вдалося прочитати картку залежності: ' + Id;
            Exit;
          end;
        except
          on E: Exception do
          begin
            Problem := 'помилка читання картки ' + Id + ': ' + E.Message;
            Exit;
          end;
        end;
        if not CardParse(Text, Card, Err) then
        begin
          Problem := 'недійсна картка залежності ' + Id + ': ' + Err;
          Exit;
        end;
        { ID каталогу та ідентичність у картці мають описувати той самий пакет.
          Інакше каталог alias-version-hash міг би прикидатися іншим id/version. }
        if (Card.Id + '-' + Card.Version <> Copy(Id, 1, Length(Id) - 8)) then
        begin
          Problem := 'ID картки не збігається з ID пакета ' + Id;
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

end.
