{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вікно стану служб. Воно не керує демоном: єдина дія - повторно прочитати
  статус. Реальний транспорт Shepherd ізольований у vy_services_host.
}
unit vy_services_app;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_actions;

const
  ServicesSourceId = 'shepherd.root';
  ServicesActionRefresh = 'services.refresh';
  ServicesItemsMax = 64;

type
  TServicesItem = record
    Name: string[31];
    Status: string[15];
    Failures: LongInt;
    OneShot: Boolean;
    Respawn: Boolean;
    Enabled: Boolean;
    Transient: Boolean;
    MessageText: string[63];
  end;

  TServicesSnapshot = record
    Count: LongInt;
    Total: LongInt;
    Item: array[0..ServicesItemsMax - 1] of TServicesItem;
  end;

  TServicesReader = function(var Snapshot: TServicesSnapshot;
    var ErrorText: string): Boolean;

procedure ServicesSetReader(Reader: TServicesReader);
function ServicesRegister: LongInt;
function ServicesRead(var Snapshot: TServicesSnapshot;
  var ErrorText: string; var Loaded: Boolean): Boolean;

implementation

uses
  vy_cells, vy_app, vy_os;

var
  Me: LongInt = -1;
  ReaderProc: TServicesReader = nil;
  CurrentSnapshot: TServicesSnapshot;
  CurrentError: string[127] = '';
  HasSnapshot: Boolean = False;

procedure ServicesSetReader(Reader: TServicesReader);
begin
  ReaderProc := Reader;
end;

function ServicesRead(var Snapshot: TServicesSnapshot;
  var ErrorText: string; var Loaded: Boolean): Boolean;
begin
  Snapshot := CurrentSnapshot;
  ErrorText := CurrentError;
  Loaded := HasSnapshot;
  ServicesRead := HasSnapshot and (CurrentError = '');
end;

function ServicesRefresh: Boolean;
var
  Fresh: TServicesSnapshot;
  ErrorText: string;
begin
  CurrentSnapshot := Default(TServicesSnapshot);
  CurrentError := '';
  HasSnapshot := False;
  if not Assigned(ReaderProc) then
  begin
    CurrentError := 'Зчитувач служб не підключено.';
    ServicesRefresh := False; Exit;
  end;
  ErrorText := '';
  if not ReaderProc(Fresh, ErrorText) then
  begin
    CurrentError := Copy(ErrorText, 1, 127);
    if CurrentError = '' then
      CurrentError := 'Не вдалося прочитати стан служб.';
    ServicesRefresh := False; Exit;
  end;
  if (Fresh.Count < 0) or (Fresh.Count > ServicesItemsMax) or
     (Fresh.Total < Fresh.Count) then
  begin
    CurrentError := 'Зчитувач повернув некоректний перелік служб.';
    ServicesRefresh := False; Exit;
  end;
  CurrentSnapshot := Fresh;
  HasSnapshot := True;
  ServicesRefresh := True;
end;

function ExecuteServicesAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
  Source: TActionSource;
  Error: TActionError;
begin
  ExecuteServicesAction := False;
  if (OwnerContext <> Me) or
     not AppKronaReadAction(ActionIndex, Action) or
     (Action.Identifier <> ServicesActionRefresh) then
    Exit;
  if not ActionSourceCreate(askService, ServicesSourceId, Source, Error) or
     not ActionSourceEqual(Action.Source, Source) then
    Exit;
  { Навіть помилка транспорту є результатом запиту: Крона має завершити
    дію, а вікно - показати пояснення замість старого стану. }
  ServicesRefresh;
  ExecuteServicesAction := True;
end;

function StateText(const Item: TServicesItem): string;
begin
  if Item.Status = 'running' then
    StateText := 'працює'
  else if Item.Status = 'starting' then
    StateText := 'стартує'
  else if Item.Status = 'stopping' then
    StateText := 'зупиняється'
  else if Item.Status = 'stopped' then
  begin
    if Item.Failures > 0 then
      StateText := 'збій'
    else if Item.OneShot then
      StateText := 'виконана'
    else
      StateText := 'зупинена';
  end
  else
    StateText := 'невідомо';
end;

procedure Draw(var G: TCellGrid);
var
  I, N: LongInt;
  Line, Mark: string;
begin
  GridClear(G);
  GridText(G, 0, 0, 'Служби Shepherd - лише перегляд', 0);
  if not HasSnapshot then
  begin
    if CurrentError = '' then
      GridText(G, 0, 2, 'Стан ще не прочитано.', 0)
    else
    begin
      GridText(G, 0, 2, 'Стан служб недоступний:', AttrInverse);
      GridText(G, 0, 4, CurrentError, 0);
    end;
    GridText(G, 0, 6, 'Оновіть перелік через меню "Служби".', 0);
    Exit;
  end;
  if CurrentSnapshot.Count = 0 then
    GridText(G, 0, 2, 'Служб не знайдено.', 0);
  N := CurrentSnapshot.Count;
  if N > 10 then
    N := 10;
  for I := 0 to N - 1 do
  begin
    if (CurrentSnapshot.Item[I].Status = 'running') then
      Mark := '+ '
    else if (CurrentSnapshot.Item[I].Failures > 0) then
      Mark := '! '
    else
      Mark := '- ';
    Line := Mark + string(CurrentSnapshot.Item[I].Name) + ': ' +
      StateText(CurrentSnapshot.Item[I]);
    if CurrentSnapshot.Item[I].Failures > 0 then
      Line := Line + ' (' + OsIntToStr(CurrentSnapshot.Item[I].Failures) + ')';
    GridText(G, 0, 2 + I, Line, 0);
  end;
  if CurrentSnapshot.Total > N then
    GridText(G, 0, 13, 'Ще не показано: ' +
      OsIntToStr(CurrentSnapshot.Total - N), AttrDim);
  GridText(G, 0, 15, 'Усього: ' + OsIntToStr(CurrentSnapshot.Total) +
    '. Доступні лише читання й оновлення.', AttrDim);
end;

function ServicesRegister: LongInt;
var
  Source: TActionSource;
  Spec: TActionSpec;
  Error: TActionError;
begin
  if Me >= 0 then
    begin ServicesRegister := Me; Exit; end;
  Me := AppDefine('Служби', 58, 17, @Draw);
  if Me < 0 then
    begin ServicesRegister := Me; Exit; end;
  if not ActionSourceCreate(askService, ServicesSourceId, Source, Error) then
    begin ServicesRegister := -1; Exit; end;
  Spec := Default(TActionSpec);
  Spec.Identifier := ServicesActionRefresh;
  Spec.Caption := 'Оновити стан служб';
  Spec.Availability := aaEnabled;
  Spec.Group := 'service';
  Spec.Order := 10;
  Spec.Contexts := [acWindow];
  if not AppKronaConnectSource(Source, [Spec], Me,
    @ExecuteServicesAction, Error) then
    begin ServicesRegister := -1; Exit; end;
  if not AppAddSource(Me, Source) then
    begin ServicesRegister := -1; Exit; end;
  if not AppActionBind(Me, ServicesActionRefresh, 'Служби', nil) then
    begin ServicesRegister := -1; Exit; end;
  ServicesRegister := Me;
end;

end.
