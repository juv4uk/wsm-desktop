{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  vyshnia-m0: демонстрація і перевірка ядра UI (віха M0, #948).

    vyshnia-m0                         сцена desktop у терміналі
    vyshnia-m0 --scene rect|empty      інша сцена
    vyshnia-m0 --pbm FILE              записати кадр у PBM (існуючий файл не чіпає)
    vyshnia-m0 --ascii                 без Unicode-блоків (для старих терміналів)
    vyshnia-m0 --invert                для світлого фону термінала
    vyshnia-m0 --selftest              перевірки відсікання й формату
    vyshnia-m0 --selftest-quick        ті самі, але коротша "мавпа" (швидка перевірка на хості)
    vyshnia-m0 --fb [ПРИСТРІЙ]         показати у фреймбуфері Linux (типово /dev/fb0)
    vyshnia-m0 --desktop [ПРИСТРІЙ]    інтерактивно: вікна й миша на фреймбуфері Linux
    vyshnia-m0 --x11                   той самий живий стіл у вікні X11 (WSL, Linux)
    vyshnia-m0 --x11 --agent           стіл, яким може керувати агент (локальний MCP)
    vyshnia-m0 --mcp                   міст MCP-клієнта до такого столу (stdio)
    vyshnia-m0 --journal ФАЙЛ          з --desktop: дописувати події (миша, клавіатура) у журнал
    vyshnia-m0 --replay ФАЙЛ           виконати записаний журнал і показати підсумковий кадр
    vyshnia-m0 --showcase              з --replay: на кадрі показу 480x270 із текстом (як у --desktop)
    vyshnia-m0 --hold N                тримати кадр N секунд (типово без кінця)

  Коди виходу: 0 успіх, 1 помилка перевірки чи запису, 2 помилка використання.
}
program vyshnia_m0;

{$mode fpc}{$H+}{$CODEPAGE UTF8}
{ Модулі поза текою програми. Редактор передає цей шлях компілятору для всіх
  модулів, тож Вишню можна зібрати з її ж редактора клавішею F9. }
{$UNITPATH ../../tools/pascal}
{$UNITPATH ../../tools/pascal/kistochka}

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  {$IFDEF UNIX}BaseUnix, cwstring,{$ENDIF}
  SysUtils, Classes,
  vy_wm_types, vy_frame, vy_out, vy_scene, vy_fb, vy_replay, vy_run, vy_agent_host,
  vy_install_host, vy_install_pkgs_host, vy_install_image_host, vy_editor_host,
  vy_editor_syntax, vy_packages_host, vy_hw_modules, vyshnia_selftests;

procedure Usage;
begin
  WriteLn('Використання: vyshnia-m0 [--scene desktop|rect|empty] [--pbm ФАЙЛ] [--ascii] [--invert] [--selftest|--selftest-quick] [--fb [ПРИСТРІЙ]] [--hold N] [--replay ФАЙЛ] [--desktop [ПРИСТРІЙ]] [--x11] [--agent] [--mcp] [--journal ФАЙЛ] [--app ПРОГРАМА] [--scale N] [--showcase] [--hw-scheme [КОРІНЬ]]');
end;

var
  I: LongInt;
  Arg, SceneName, PbmPath, Err: string;
  Ascii, Light, DoSelfTest, Quiet, UseFb, UseDesktop, UseShowcase: Boolean;
  FbDev, ReplayPath, JournalFile, AppPath: string;
  HoldSec, Code: LongInt;
  Wm: TWm;
  Lines: TStringList;
  PX, PY, K: LongInt;
  F: TFrame;
begin
  { Системна кодова сторінка - UTF-8 до будь-якої роботи з текстом.
    Усе дерево перекодоване в UTF-8, тож RTL не повинен перекодовувати
    UTF-8-літерали в системну сторінку: під локаллю без UTF-8 кожне
    присвоєння в ShortString/AnsiString дало б "?" замість кирилиці.
    Ставимо явно, не покладаючись на локаль процесу. }
  DefaultSystemCodePage := CP_UTF8;
  DefaultFileSystemCodePage := CP_UTF8;
  DefaultRTLFileSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  {$IFDEF WINDOWS}
  SetConsoleOutputCP(CP_UTF8);
  {$ENDIF}
  SceneName := 'desktop';
  PbmPath := '';
  Ascii := False;
  Light := False;
  DoSelfTest := False;
  UseFb := False;
  UseDesktop := False;
  UseShowcase := False;
  ReplayPath := '';
  JournalFile := '';
  AppPath := '';
  FbDev := '/dev/fb0';
  HoldSec := 0;
  I := 1;
  while I <= ParamCount do
  begin
    Arg := ParamStr(I);
    if Arg = '--scene' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      SceneName := ParamStr(I);
    end
    else if Arg = '--pbm' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      PbmPath := ParamStr(I);
    end
    else if Arg = '--fb' then
    begin
      UseFb := True;
      if (I < ParamCount) and (Copy(ParamStr(I + 1), 1, 2) <> '--') then
      begin
        Inc(I);
        FbDev := ParamStr(I);
      end;
    end
    else if Arg = '--desktop' then
    begin
      UseDesktop := True;
      if (I < ParamCount) and (Copy(ParamStr(I + 1), 1, 2) <> '--') then
      begin
        Inc(I);
        FbDev := ParamStr(I);
      end;
    end
    else if Arg = '--agent' then DesktopAgent := True
    else if Arg = '--mcp' then
      Halt(AgentBridge)
    else if Arg = '--x11' then
    begin
      UseDesktop := True;
      FbDev := GetEnvironmentVariable('DISPLAY');
      if (FbDev = '') or (FbDev[1] <> ':') then FbDev := ':0';
    end
    else if Arg = '--replay' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      ReplayPath := ParamStr(I);
    end
    else if Arg = '--journal' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      JournalFile := ParamStr(I);
    end
    else if Arg = '--app' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      AppPath := ParamStr(I);
    end
    else if Arg = '--scale' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      Val(ParamStr(I), SceneScale, Code);
      if (Code <> 0) or (SceneScale < 1) or (SceneScale > 8) then begin Usage; Halt(2); end;
    end
    else if Arg = '--appcheck' then
    begin
      Inc(I);
      if I + 1 > ParamCount then begin Usage; Halt(2); end;
      AppCheck(ParamStr(I), ParamStr(I + 1));
      Halt(0);
    end
    else if Arg = '--hold' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      Val(ParamStr(I), HoldSec, Code);
      if (Code <> 0) or (HoldSec < 0) then begin Usage; Halt(2); end;
    end
    else if Arg = '--showcase' then UseShowcase := True
    else if Arg = '--hw-scheme' then
    begin
      Arg := '';
      if I + 1 <= ParamCount then
        Arg := ParamStr(I + 1);
      if (Arg <> '') and (Arg[1] = '-') then
        Arg := '';
      if not HwBuildScheme(Arg, Err, SceneName) then
      begin
        WriteLn(StdErr, 'hw-scheme: ', SceneName);
        Halt(1);
      end;
      Write(Err);
      Halt(0);
    end
    else if Arg = '--ascii' then Ascii := True
    else if Arg = '--invert' then Light := True
    else if Arg = '--selftest' then DoSelfTest := True
    else if Arg = '--selftest-quick' then
    begin
      DoSelfTest := True;
      MonkeySteps := 400;
    end
    else begin Usage; Halt(2); end;
    Inc(I);
  end;

  { Host-адаптер існує лише у звичайному процесі; самотести залишаються ізольованими. }
  if not DoSelfTest then
  begin
    InstallerHostBindHardware;
    InstallerHostBindImage;
    InstallerHostBindPackages(GetEnvironmentVariable('WSM_BAZAR_SOURCE'));
    EditorHostBind;
    EditorSyntaxInstall;
    PackagesHostBind;
  end;

  if UseDesktop then
  begin
    Err := RunDesktop(FbDev, JournalFile, AppPath);
    if Err = '' then
      Halt(0);          { вихід командою "вийти" або хрестиком вікна }
    WriteLn(Err);
    Halt(1);
  end;

  if DoSelfTest then
  begin
    RunSelfTests;
    if Failures > 0 then
    begin
      WriteLn(Failures, ' перевірок не пройдено');
      Halt(1);
    end;
    WriteLn('усі перевірки пройдено');
    Halt(0);
  end;

  if ReplayPath <> '' then
  begin
    if not FileExists(ReplayPath) then
    begin
      WriteLn('немає файла: ', ReplayPath);
      Halt(1);
    end;
    if UseShowcase then
      BuildShowcase(Wm, F)
    else
      BuildDesktop(Wm, F);
    PX := 0; PY := 0;
    Lines := TStringList.Create;
    Lines.LoadFromFile(ReplayPath);
    for K := 0 to Lines.Count - 1 do
    begin
      Err := ReplayLine(Wm, F, PX, PY, Lines[K]);
      if Err <> '' then
      begin
        WriteLn(Err);
        Lines.Free;
        Halt(1);
      end;
      if Wm.QuitRequested then
        Break;   { команда "вийти" зупиняє сеанс: решта журналу не виконується }
    end;
    Lines.Free;
  end
  else if not BuildScene(SceneName, F) then
  begin
    WriteLn('невідома сцена: ', SceneName);
    Halt(2);
  end;
  Quiet := (PbmPath <> '') or UseFb;
  if PbmPath <> '' then
  begin
    Err := WritePbm(F, PbmPath);
    if Err <> '' then
    begin
      WriteLn(Err);
      Halt(1);
    end;
  end;
  if UseFb then
  begin
    Err := ShowOnFramebuffer(F, FbDev, HoldSec);
    if Err <> '' then
    begin
      WriteLn(Err);
      Halt(1);
    end;
  end;
  if not Quiet then
    PrintFrame(F, Ascii, Light);
end.
