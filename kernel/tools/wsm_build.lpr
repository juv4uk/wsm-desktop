{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Збірка образу «Вишні» однією програмою, замість послідовності команд у bash:

    wsm_build КОРІНЬ_РЕПО [ТЕКА_ВИХОДУ]

  Потрібні змінні FPC_COMPILER (вбудований ppcrossx64), FPC_RTL (його RTL) і,
  якщо fpc немає в PATH, FPC_HOST_COMPILER. Мережі, git, ld і дискових утиліт
  не потрібно: компонувальник, читач ELF і складання образу свої.
}
program wsm_build;

{$mode fpc}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, process;

var
  Root, OutDir, Cross, Rtl, Host: string;

procedure Fail(const What: string);
begin
  WriteLn(StdErr, 'K0-BUILD-FAIL: ', What);
  Halt(1);
end;

{ Запускає програму; її вивід показує лише тоді, коли вона впала або Show. }
procedure Run(const What, Exe: string; const Args: array of string; Show: Boolean);
var
  Text_, Errors: AnsiString;
  Status, I: LongInt;
  P: TProcess;
begin
  P := TProcess.Create(nil);
  P.Executable := Exe;
  for I := 0 to High(Args) do
    P.Parameters.Add(Args[I]);
  P.CurrentDirectory := Root;
  if P.RunCommandLoop(Text_, Errors, Status) <> 0 then
    Fail(What + ': не запускається ' + Exe);
  if (Status <> 0) or (P.ExitStatus <> 0) then
  begin
    WriteLn(StdErr, Text_, Errors);
    Fail(What);
  end;
  if Show then
    Write(Text_);
  P.Free;
end;

procedure Run(const What, Exe: string; const Args: array of string);
begin
  Run(What, Exe, Args, False);
end;

function Env(const Name, Fallback: string): string;
begin
  Result := GetEnvironmentVariable(Name);
  if Result = '' then
    Result := Fallback;
end;

{ Прибирає попередній результат, щоб старий файл не видали за новий. }
procedure CleanDir(const Dir: string);
var
  Found: TSearchRec;
begin
  if not ForceDirectories(Dir) then
    Fail('не створити теку ' + Dir);
  if FindFirst(Dir + '/*', faAnyFile, Found) = 0 then
  begin
    repeat
      if (Found.Attr and faDirectory) = 0 then
        DeleteFile(Dir + '/' + Found.Name);
    until FindNext(Found) <> 0;
    FindClose(Found);
  end;
end;

{ Єдина відповідь компонувальника FPC: перелік об'єктів. }
function LinkResponse(const DirA, DirB: string): string;
var
  Count: LongInt;

  procedure Look(const Dir: string);
  var
    Found: TSearchRec;
  begin
    if Dir = '' then
      Exit;
    if FindFirst(Dir + '/link*.res', faAnyFile, Found) = 0 then
    begin
      repeat
        Result := Dir + '/' + Found.Name;
        Inc(Count);
      until FindNext(Found) <> 0;
      FindClose(Found);
    end;
  end;

begin
  Result := '';
  Count := 0;
  Look(DirA);
  Look(DirB);
  if Count <> 1 then
    Fail('очікувано один link*.res, знайдено ' + IntToStr(Count));
end;

procedure HostTool(const Name, ExtraUnits: string);
var
  Source: string;
begin
  Source := Root + '/kernel/tools/' + Name + '.lpr';
  if ExtraUnits = '' then
    Run(Name, Host, ['-Mobjfpc', '-Sh', '-O2', '-FU' + OutDir + '/host-units',
      '-FE' + OutDir + '/host-bin', Source])
  else
    Run(Name, Host, ['-Mobjfpc', '-Sh', '-O2', '-Fu' + ExtraUnits,
      '-FU' + OutDir + '/host-units', '-FE' + OutDir + '/host-bin', Source]);
end;

var
  Version_: AnsiString;
  Elf, Link_, Entry, Image, UsbDefine, HvDefine: string;
begin
  if (ParamCount < 1) or (ParamCount > 2) then
    Fail('використання: wsm_build КОРІНЬ_РЕПО [ТЕКА_ВИХОДУ]');
  Root := ExpandFileName(ParamStr(1));
  if ParamCount = 2 then
    OutDir := ExpandFileName(ParamStr(2))
  else
    OutDir := Root + '/kernel/out';
  Cross := Env('FPC_COMPILER', '');
  Rtl := Env('FPC_RTL', '');
  Host := Env('FPC_HOST_COMPILER', Env('FPC', ''));
  if Host = '' then
    Host := ExeSearch('fpc', GetEnvironmentVariable('PATH'));
  if not FileExists(Cross) then
    Fail('FPC_COMPILER не задано або такого файла немає');
  if not DirectoryExists(Rtl) then
    Fail('FPC_RTL не вказує на вбудовану RTL');
  if not FileExists(Host) then
    Fail('FPC_HOST_COMPILER має вказувати на рідний FPC 3.3.1');
  if not RunCommand(Host, ['-iV'], Version_) or (Trim(Version_) <> '3.3.1') then
    Fail('потрібен FPC 3.3.1, а це ' + Trim(Version_));

  CleanDir(OutDir + '/units');
  CleanDir(OutDir + '/bin');
  CleanDir(OutDir + '/host-units');
  CleanDir(OutDir + '/host-bin');
  CleanDir(OutDir + '/efi');
  Image := OutDir + '/wsm-k0-uefi.img';
  DeleteFile(OutDir + '/kernel-x86_64');
  DeleteFile(Image);
  if not ForceDirectories(Root + '/kernel/boot') then
    Fail('не створити kernel/boot');

  HostTool('wsm_elf', '');
  HostTool('wsm_link', '');
  HostTool('wsm_boot_image', Root + '/tools/pascal');
  Elf := OutDir + '/host-bin/wsm_elf';
  Link_ := OutDir + '/host-bin/wsm_link';

  { Корінь збірки ядра: program wsm_kernel (ADR 0033, H5). -dWSM_KERNEL каже шару
    vy_os узяти ядрову реалізацію; без нього збиралася б хостова гілка. }
  { Пробна збірка для справжнього комп'ютера: WSM_USB_PHYSICAL=1 дозволяє
    драйверу xHCI керувати контролером поза гіпервізором. Без змінної образ той
    самий, що й був: на залізі USB лише оглядається. Одиниці перед цим вичищені,
    тож старий об'єктний файл без прапорця лишитися не може. }
  UsbDefine := '-dWSM_KERNEL';
  if Env('WSM_USB_PHYSICAL', '') = '1' then
  begin
    UsbDefine := '-dWSM_USB_PHYSICAL';
    WriteLn('ПРОБНА ЗБІРКА: драйвер USB керуватиме справжнім контролером');
  end;
  { Гіпервізор є опційним режимом: «Вишня» мусить збиратися й працювати без нього,
    тож модуль потрапляє в ядро лише на явне прохання. }
  HvDefine := '-dWSM_KERNEL';
  if Env('WSM_HYPERVISOR', '') = '1' then
  begin
    HvDefine := '-dWSM_HYPERVISOR';
    WriteLn('ЗБІРКА З ГІПЕРВІЗОРОМ');
  end;
  Run('ядро не компілюється', Cross, ['-Tembedded', '-Px86_64', '-n', '-Sh', '-dWSM_KERNEL', UsbDefine, HvDefine,
    '-Fu' + Rtl, '-Fu' + Root + '/kernel/src', '-Fu' + Root + '/kernel',
    '-Fu' + Root + '/tools/pascal', '-Fu' + Root + '/ui/src', '-Fi' + Root + '/ui/src',
    '-FU' + OutDir + '/units', '-FE' + OutDir + '/bin', '-Cn', '-O2', '-al',
    Root + '/kernel/src/wsm_kernel.lpr']);
  Entry := OutDir + '/units/wsm.entry.o';
  if not FileExists(Entry) then
    Entry := OutDir + '/units/wsm_entry.o';
  Run('вхід ядра не експортує _start', Elf, ['defines', Entry, '_start']);
  Run('компонування ядра', Link_,
    [OutDir + '/kernel-x86_64', LinkResponse(OutDir + '/bin', OutDir + '/units')]);
  Run('у ядрі лишилися невизначені символи', Elf, ['undefined', OutDir + '/kernel-x86_64']);

  Run('завантажувач не компілюється', Cross, ['-Tembedded', '-Px86_64', '-n', '-Sh', UsbDefine, HvDefine,
    '-Fu' + Rtl, '-Fu' + Root + '/kernel/src', '-FU' + OutDir + '/efi', '-FE' + OutDir + '/efi', '-Cn', '-O2',
    Root + '/kernel/loader/wsm_loader.lpr']);
  Run('компонування завантажувача', Link_,
    ['--efi', Root + '/kernel/boot/BOOTX64.EFI', LinkResponse(OutDir + '/efi', '')]);

  { Порожній диск стану для запуску: на ньому Вишня пам'ятає налаштування. }
  Run('wsm_komora_tool', Host, ['-Mobjfpc', '-Sh', '-O2', '-Fu' + Root + '/tools/pascal', '-Fu' + Root + '/ui/src', '-Fi' + Root + '/ui/src',
    '-FU' + OutDir + '/host-units', '-FE' + OutDir + '/host-bin',
    Root + '/tools/pascal/wsm_komora_tool.pas']);
  Run('складання диска стану', OutDir + '/host-bin/wsm_komora_tool',
    ['make-state', OutDir + '/wsm-state-template.disk', '16']);

  Run('складання образу', OutDir + '/host-bin/wsm_boot_image',
    [Image, OutDir + '/esp.fat', Root + '/kernel/boot/BOOTX64.EFI', OutDir + '/kernel-x86_64'], True);
  WriteLn('K0_COMPILE=PASS');
  WriteLn('K0_FREESTANDING_LINK=PASS');
  WriteLn('K0_UNRESOLVED_SYMBOLS=NONE');
  WriteLn('K0_UEFI_IMAGE=', Image);
end.
