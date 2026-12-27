{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Сторінки стану «Вишні»: «Щиток», «Служби», «Система» й «Залізо».

  Винесено з vy_wm, щоб менеджер вікон не ріс разом із кожною сторінкою.
  Типи беремо з vy_wm_types, а хелпери вікон (RaiseIfOpen, OpenDlgWindow,
  RemoveWindow, WinIndexById) — з vy_wm у реалізації: інтерфейс vy_wm про
  цей unit не знає, тож обіг замикається лише в реалізації.
}
unit vy_wm_pages;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_sysinfo{$IFNDEF WSM_KERNEL}, vy_shepherd{$ENDIF}, vy_wm_windows, vy_wm_core;


{ Сторінка "Служби" (ADR 0026): стан служб Shepherd, лише читання. Show приймає готовий перелік
  (для перевірок без сокета), Open питає сокет Wm.SvcSocket. }
procedure WmServicesOpen(var Wm: TWm; var Damage: TRegion);
{$IFNDEF WSM_KERNEL}procedure WmServicesShow(var Wm: TWm; const SL: TShList; const Err: string; var Damage: TRegion);{$ENDIF}
procedure WmServicesTake(var Wm: TWm; var Damage: TRegion);
{ Сторінка "Система" (ADR 0027): покоління, ядро, пакети Guix, лише читання. Show малює готовий
  розбір (для перевірок без файлів), Open читає з Wm.SysRoot. }
procedure WmSystemOpen(var Wm: TWm; var Damage: TRegion);
procedure WmSystemShow(var Wm: TWm; const Info: TSysInfo; const Err: string; var Damage: TRegion);
procedure WmSystemTake(var Wm: TWm; var Damage: TRegion);
{ Вікно "Залізо": на чому завантажилась система. Рядки дає ядро (OsHardwareLine),
  по HwRowsPerPage на сторінку, щоб перелік читався й гортався самою клавіатурою. }
procedure WmHardwareOpen(var Wm: TWm; var Damage: TRegion);
procedure WmHardwareTake(var Wm: TWm; var Damage: TRegion);
function WmHardwarePages: LongInt;
procedure WmDashOpen(var Wm: TWm; var Damage: TRegion);
procedure WmDashTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_wm, vy_wm_settings, vy_wm_about, vy_ctrl, vy_os, vy_frametime, vy_seed,
  vy_bootlist{$IFNDEF WSM_KERNEL}, vy_net{$ENDIF};


{ Щиток: зведений стан системи на одній сторінці. Лише читає вже наявні дані; нічого не міняє. }
procedure WmDashOpen(var Wm: TWm; var Damage: TRegion);
var
  L: LongInt;
  {$IFNDEF WSM_KERNEL}
  Info: TNetInfo;
  S: string;
  {$ENDIF}
begin
  if RaiseIfOpen(Wm, Wm.DashId, Damage) then
    Exit;
  {$IFNDEF WSM_KERNEL}
  NetRead(Info, NetSysDir, NetFibFile);
  {$ENDIF}
  DlgInit(Wm.DashDlg);
  Wm.DashDlg.CancelCmd := 2;
  DlgLabel(Wm.DashDlg, 8, 6, 'Стан системи');
  L := DlgList(Wm.DashDlg, 8, 16, 250, 4 + 10 * 9);
  DlgListAdd(Wm.DashDlg, L, 'Працює: ' + FormatUptime((FtNowUs - Wm.StartUs) div 1000000));
  if Wm.ClockText = '' then
    DlgListAdd(Wm.DashDlg, L, 'Час: невідомо')
  else
    DlgListAdd(Wm.DashDlg, L, 'Час: ' + string(Wm.ClockText));
  DlgListAdd(Wm.DashDlg, L, 'Екран: ' + OsIntToStr(Wm.ScreenW) + 'x' + OsIntToStr(Wm.ScreenH));
  DlgListAdd(Wm.DashDlg, L, 'Вікон відкрито: ' + OsIntToStr(Wm.Count));
  {$IFDEF WSM_KERNEL}
  { Купу й час кадру ядро ще не міряє, тож нулів не показуємо. }
  DlgListAdd(Wm.DashDlg, L, 'Мережа: у ядрі ще немає');
  {$ELSE}
  DlgListAdd(Wm.DashDlg, L, 'Пам''ять: ' + OsIntToStr(GetFPCHeapStatus.CurrHeapUsed div 1024) + ' кБ');
  DlgListAdd(Wm.DashDlg, L, 'Кадр: ' + FtMs(FtAvg) + ', гірший ' + FtMs(FtMax));
  if Info.Count = 0 then
    DlgListAdd(Wm.DashDlg, L, 'Мережа: немає пристроїв')
  else
    DlgListAdd(Wm.DashDlg, L, 'Мережа: ' + string(Info.Iface[0].Name) + ', ' + NetStateName(string(Info.Iface[0].State)));
  S := 'Адреса: ';
  if Info.AddrCount = 0 then
    S := S + 'немає'
  else
  begin
    S := S + string(Info.Addr[0]);                 { решта адрес не вміщається в рядок: лише число }
    if Info.AddrCount > 1 then
      S := S + ' +' + OsIntToStr(Info.AddrCount - 1);
  end;
  DlgListAdd(Wm.DashDlg, L, S);
  {$ENDIF}
  DlgListAdd(Wm.DashDlg, L, 'Зерно: ' + OsIntToStr(SeedValue));
  DlgButton(Wm.DashDlg, 8, 112, 72, 'Оновити', 1, True);
  DlgButton(Wm.DashDlg, 86, 112, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 272, 142, @Wm.DashDlg, 'Щиток', Wm.DashId, Damage);
end;

{ Рядок s не довший за Max символів, обрізаний по пробілу; решта в Rest. }
procedure CutWords(const S: string; Max: LongInt; var Head, Rest: string);
var
  W: UnicodeString;
  K: LongInt;
begin
  W := UTF8Decode(S);
  if Length(W) <= Max then
  begin
    Head := S;
    Rest := '';
    Exit;
  end;
  K := Max;
  while (K > 1) and (W[K + 1] <> ' ') do
    Dec(K);
  if K <= 1 then
    K := Max;
  Head := UTF8Encode(Copy(W, 1, K));
  Rest := UTF8Encode(OsTrim(Copy(W, K + 1, Length(W))));
end;

{$IFDEF WSM_KERNEL}
{ У ядрі немає ні мережі, ні служб - і типу TShList теж немає, тож
  заглушки нема: оголошення теж під тим самим IFNDEF. }
{$ELSE}
procedure WmServicesShow(var Wm: TWm; const SL: TShList; const Err: string; var Damage: TRegion);
var
  L, K, N, Run, Fail: LongInt;
  A, B: string;
begin
  if RaiseIfOpen(Wm, Wm.SvcId, Damage) then
    Exit;
  DlgInit(Wm.SvcDlg);
  Wm.SvcDlg.CancelCmd := 2;
  DlgLabel(Wm.SvcDlg, 8, 6, 'Служби Shepherd (лише читання)');
  L := DlgList(Wm.SvcDlg, 8, 16, 250, 4 + 10 * 10);
  Run := 0;
  Fail := 0;
  A := '';
  B := '';
  if Err <> '' then
  begin
    DlgListAdd(Wm.SvcDlg, L, 'Стан служб недоступний');
    CutWords(Err, 38, A, B);
  end
  else
  begin
    N := SL.Count;
    if N > 15 then
      N := 15;
    for K := 0 to SL.Count - 1 do
    begin
      if SL.Item[K].Status = 'running' then
        Inc(Run);
      if (SL.Item[K].Status = 'stopped') and (SL.Item[K].Failures > 0) then
        Inc(Fail);
    end;
    for K := 0 to N - 1 do
      DlgListAdd(Wm.SvcDlg, L, ShLine(SL.Item[K]));
    if SL.Total > N then
      DlgListAdd(Wm.SvcDlg, L, '... ще ' + OsIntToStr(SL.Total - N) + ' не показано');
    A := 'Усього ' + OsIntToStr(SL.Total) + ', працює ' + OsIntToStr(Run) + ', збій ' + OsIntToStr(Fail);
    if (SL.Count > 0) and (SL.Item[0].Status = 'stopped') and (SL.Item[0].Failures > 0) then
      B := 'Збій: ' + string(SL.Item[0].Name) + ': ' + string(SL.Item[0].Msg);   { перша після сортування }
  end;
  DlgLabel(Wm.SvcDlg, 8, 126, A);
  DlgLabel(Wm.SvcDlg, 8, 136, B);
  DlgButton(Wm.SvcDlg, 8, 150, 72, 'Оновити', 1, True);
  DlgButton(Wm.SvcDlg, 86, 150, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 272, 174, @Wm.SvcDlg, 'Служби', Wm.SvcId, Damage);
end;
{$ENDIF}

{$IFDEF WSM_KERNEL}
{ У ядрі немає ні мережі, ні служб: WmServicesOpen там нічого не показує.
  Заглушка чесніша за процедуру, яка тягне vy_net і vy_shepherd
  у збірку ядра. }
procedure WmServicesOpen(var Wm: TWm; var Damage: TRegion);
begin
end;
{$ELSE}
procedure WmServicesOpen(var Wm: TWm; var Damage: TRegion);
var
  SL: TShList;
  Err: string;
begin
  if RaiseIfOpen(Wm, Wm.SvcId, Damage) then
    Exit;
  Err := ShStatus(Wm.SvcSocket, SL);
  WmServicesShow(Wm, SL, Err, Damage);
end;
{$ENDIF}

procedure WmServicesTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
begin
  I := WinIndexById(Wm, Wm.SvcId);
  if I < 0 then
  begin
    Wm.SvcId := 0;
    Exit;
  end;
  R := DlgTakeResult(Wm.SvcDlg);
  case R of
    1:
      begin
        RemoveWindow(Wm, I, Damage);          { перепитати Shepherd }
        Wm.SvcId := 0;
        WmServicesOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SvcId := 0;
      end;
  end;
end;

{ Рядок списку не довший за Max байтів і не обірваний посеред символу UTF-8. }
function FitBytes(const S: string; Max: LongInt): string;
var
  K: LongInt;
begin
  if Length(S) <= Max then
    Exit(S);
  K := Max;
  while (K > 0) and ((Ord(S[K + 1]) and $C0) = $80) do
    Dec(K);
  FitBytes := Copy(S, 1, K);
end;

{ Рядки про диски від ядра (K6, хук шару ОС). Повертає, скільки рядків додано. }
function SysAddStorage(var Wm: TWm; L: LongInt): LongInt;
var
  I: LongInt;
  S: string;
begin
  SysAddStorage := 0;
  for I := 0 to OsStorageLines - 1 do
    if OsStorageLine(I, S) then
    begin
      DlgListAdd(Wm.SysDlg, L, FitBytes(S, 44));
      Inc(SysAddStorage);
    end;
  for I := 0 to OsFirmwareLines - 1 do
    if OsFirmwareLine(I, S) then
    begin
      DlgListAdd(Wm.SysDlg, L, FitBytes(S, 44));
      Inc(SysAddStorage);
    end;
end;

procedure WmSystemShow(var Wm: TWm; const Info: TSysInfo; const Err: string; var Damage: TRegion);
var
  L, K, N: LongInt;
  Stor: LongInt;
  A, B, Gn: string;
  Power: TOsPowerCapability;
  H: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.SysId, Damage) then
    Exit;
  DlgInit(Wm.SysDlg);
  Wm.SysDlg.CancelCmd := 2;
{$IFDEF WSM_KERNEL}
  DlgLabel(Wm.SysDlg, 8, 6, 'Власна система «Вишня»');
{$ELSE}
  DlgLabel(Wm.SysDlg, 8, 6, 'Система Guix (лише читання)');
{$ENDIF}
  L := DlgList(Wm.SysDlg, 8, 16, 250, 4 + 10 * 10);
  A := '';
  B := '';
  if Err <> '' then
  begin
{$IFDEF WSM_KERNEL}
    { У власному ядрі Guix нема: це не збій, тож помилку не показуємо. }
    DlgListAdd(Wm.SysDlg, L, 'Ядро: власне, на FPC');
    SysAddStorage(Wm, L);
{$ELSE}
    DlgListAdd(Wm.SysDlg, L, 'Стан системи недоступний');
    SysAddStorage(Wm, L);
    CutWords(Err, 38, A, B);
{$ENDIF}
  end
  else
  begin
    DlgListAdd(Wm.SysDlg, L, FitBytes('Ядро: ' + string(Info.Kernel), 44));
    Stor := SysAddStorage(Wm, L);
    if Info.Gen >= 0 then Gn := OsIntToStr(Info.Gen) else Gn := '?';
    DlgListAdd(Wm.SysDlg, L, FitBytes('Покоління: ' + Gn + ' з ' + OsIntToStr(Info.GenCount), 44));
    case Info.Booted of
      1: DlgListAdd(Wm.SysDlg, L, 'Завантажена: та сама');
      2: DlgListAdd(Wm.SysDlg, L, 'Завантажена: інша');
    else
      DlgListAdd(Wm.SysDlg, L, 'Завантажена: невідомо');
    end;
    DlgListAdd(Wm.SysDlg, L, 'Пакетів: ' + OsIntToStr(Info.PkgTotal));
    N := Info.PkgCount;
    { Список вміщує ListMax рядків: рядки про диски забирають місце в переліку пакетів. }
    K := 11;
    if K > Stor then K := K - Stor else K := 0;
    if N > K then
      N := K;
    for K := 0 to N - 1 do
      DlgListAdd(Wm.SysDlg, L, FitBytes(string(Info.Pkg[K].Name) + ' ' + string(Info.Pkg[K].Version), 44));
    if Info.PkgTotal > N then
      DlgListAdd(Wm.SysDlg, L, '... ще ' + OsIntToStr(Info.PkgTotal - N) + ' не показано');
    if Info.Booted = 2 then
    begin
      A := 'Потрібне перезавантаження: систему';
      B := 'змінено після завантаження.';
    end
    else
      A := 'Зміни системи тут не вносяться.';
  end;
  DlgLabel(Wm.SysDlg, 8, 126, A);
  DlgLabel(Wm.SysDlg, 8, 136, B);
  DlgButton(Wm.SysDlg, 8, 150, 72, 'Оновити', 1, True);
  DlgButton(Wm.SysDlg, 86, 150, 72, 'Закрити', 2, False);
  DlgButton(Wm.SysDlg, 164, 150, 72, 'Залізо', 5, False);
  { Живлення керується з самої системи; там, де ядро його не дає, кнопок нема. }
  Power := OsPowerCapability;
  H := 174;
  if Power.CanShutdown or Power.CanReboot then
  begin
    H := 196;
    if Power.CanShutdown then
      DlgButton(Wm.SysDlg, 8, 172, 72, 'Вимкнути', 3, False);
    if Power.CanReboot then
      DlgButton(Wm.SysDlg, 86, 172, 110, 'Перезавантажити', 4, False);
    { лише там, де ядро дістає записи прошивки }
    if BootAvailable then
      DlgButton(Wm.SysDlg, 202, 172, 62, 'Запуск з', 6, False);
  end;
  OpenDlgWindow(Wm, 272, H, @Wm.SysDlg, 'Система', Wm.SysId, Damage);
end;

procedure WmSystemOpen(var Wm: TWm; var Damage: TRegion);
var
  Info: TSysInfo;
  Err: string;
begin
  if RaiseIfOpen(Wm, Wm.SysId, Damage) then
    Exit;
  Err := SysRead(Wm.SysRoot, Info);
  WmSystemShow(Wm, Info, Err, Damage);
end;

procedure WmSystemTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.SysId);
  if I < 0 then
  begin
    Wm.SysId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.SysDlg) of
    3: WmPowerAsk(Wm, cmPowerOff, Damage);       { незбережене не губимо мовчки }
    4: WmPowerAsk(Wm, cmPowerReboot, Damage);
    5: WmHardwareOpen(Wm, Damage);
    6: WmBootOpen(Wm, Damage);
    1:
      begin
        RemoveWindow(Wm, I, Damage);          { перечитати файли }
        Wm.SysId := 0;
        WmSystemOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SysId := 0;
      end;
  end;
end;

const
  HwRowsPerPage = 12;
  HwLinesMax = 256;          { запобіжник, якщо хук ніколи не скаже "кінець" }

function HwLineCount: LongInt;
var
  S: string;
begin
  HwLineCount := 0;
  while (HwLineCount < HwLinesMax) and OsHardwareLine(HwLineCount, S) do
    Inc(HwLineCount);
end;

function WmHardwarePages: LongInt;
begin
  WmHardwarePages := (HwLineCount + HwRowsPerPage - 1) div HwRowsPerPage;
  if WmHardwarePages < 1 then
    WmHardwarePages := 1;
end;

procedure HwShow(var Wm: TWm; var Damage: TRegion);
var
  L, I, Pages: LongInt;
  S: string;
begin
  Pages := WmHardwarePages;
  if Wm.HwPage >= Pages then
    Wm.HwPage := Pages - 1;
  if Wm.HwPage < 0 then
    Wm.HwPage := 0;
  DlgInit(Wm.HwDlg);
  Wm.HwDlg.CancelCmd := 2;
  DlgLabel(Wm.HwDlg, 8, 6, 'На чому завантажилась «Вишня»');
  L := DlgList(Wm.HwDlg, 8, 16, 298, 4 + HwRowsPerPage * ListRowH);
  for I := Wm.HwPage * HwRowsPerPage to (Wm.HwPage + 1) * HwRowsPerPage - 1 do
    if OsHardwareLine(I, S) then
      DlgListAdd(Wm.HwDlg, L, S);
  if HwLineCount = 0 then
    DlgListAdd(Wm.HwDlg, L, 'Ядро не дало переліку заліза');
  DlgLabel(Wm.HwDlg, 8, 144, 'Сторінка ' + OsIntToStr(Wm.HwPage + 1) + ' з ' + OsIntToStr(Pages));
  DlgButton(Wm.HwDlg, 8, 156, 72, 'Далі', 7, True);
  DlgButton(Wm.HwDlg, 86, 156, 72, 'Назад', 6, False);
  DlgButton(Wm.HwDlg, 164, 156, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 314, 180, @Wm.HwDlg, 'Залізо', Wm.HwId, Damage);
end;

procedure WmHardwareOpen(var Wm: TWm; var Damage: TRegion);
begin
  if RaiseIfOpen(Wm, Wm.HwId, Damage) then
    Exit;
  Wm.HwPage := 0;
  HwShow(Wm, Damage);
end;

procedure WmHardwareTake(var Wm: TWm; var Damage: TRegion);
var
  I, Cmd: LongInt;
begin
  I := WinIndexById(Wm, Wm.HwId);
  if I < 0 then
  begin
    Wm.HwId := 0;
    Exit;
  end;
  Cmd := DlgTakeResult(Wm.HwDlg);
  case Cmd of
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.HwId := 0;
      end;
    6, 7:
      begin
        { По колу: з останньої сторінки "Далі" веде на першу. }
        if Cmd = 7 then
          Wm.HwPage := (Wm.HwPage + 1) mod WmHardwarePages
        else
          Wm.HwPage := (Wm.HwPage + WmHardwarePages - 1) mod WmHardwarePages;
        RemoveWindow(Wm, I, Damage);
        Wm.HwId := 0;
        HwShow(Wm, Damage);
      end;
  end;
end;

procedure WmDashTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
begin
  I := WinIndexById(Wm, Wm.DashId);
  if I < 0 then
  begin
    Wm.DashId := 0;
    Exit;
  end;
  R := DlgTakeResult(Wm.DashDlg);
  case R of
    1:
      begin
        RemoveWindow(Wm, I, Damage);          { перечитати числа }
        Wm.DashId := 0;
        WmDashOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.DashId := 0;
      end;
  end;
end;

end.
