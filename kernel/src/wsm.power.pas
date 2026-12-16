{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вимкнення й перезавантаження (задача #1817).

  Рішення про спосіб винесено в ЧИСТІ функції, які можна перевірити
  селфтестом без реального вимкнення. Саме введення-виведення — в
  асемблері, окремо.
}
unit wsm.power;

{$ASMMODE INTEL}

interface

type
  { Що саме робити при вимкненні. Порядок — від найнадійнішого. }
  TWsmPowerPlan = (
    ppAcpiS5,      { ACPI: записати SLP_TYP|SLP_EN у PM1a_CNT }
    ppQemuPort,    { QEMU: outw($604, $2000) }
    ppNone         { нема чим вимикати — чесно кажемо }
  );

const
  { QEMU/Bochs: порт вимкнення. }
  WSM_POWER_QEMU_PORT = $0604;
  WSM_POWER_QEMU_VALUE = $2000;

  { ACPI S5: біт SLP_EN і значення SLP_TYP зсунуте на 10. }
  WSM_POWER_SLP_EN = $2000;
  WSM_POWER_S5_TYP = 5;

  { Контролер клавіатури: команда скидання. }
  WSM_REBOOT_PORT = $0064;
  WSM_REBOOT_CMD = $FE;

{ Вибір способу вимкнення.
  Pm1aCnt — адреса блока керування з FADT; 0 означає «невідома».
  Qemu — чи впізнали ознаки QEMU. }
function WsmPowerChoose(Pm1aCnt: Word; Qemu: Boolean): TWsmPowerPlan;

{ Значення для запису в PM1a_CNT при S5. }
function WsmPowerS5Value(SlpTyp: Byte): Word;

{ Виконати вимкнення. НЕ повертається, якщо вдалось. }
procedure WsmPowerOff(Pm1aCnt: Word; Qemu: Boolean);

{ Перезавантажити. НЕ повертається. }
procedure WsmReboot;

implementation

function WsmPowerChoose(Pm1aCnt: Word; Qemu: Boolean): TWsmPowerPlan;
begin
  { ACPI — найзагальніший шлях. Адреса мусить бути ненульова й
    вирівняна: PM1a_CNT завжди парний порт. }
  if (Pm1aCnt <> 0) and ((Pm1aCnt and 1) = 0) then
    Exit(ppAcpiS5);
  if Qemu then
    Exit(ppQemuPort);
  Result := ppNone;
end;

function WsmPowerS5Value(SlpTyp: Byte): Word;
begin
  Result := (Word(SlpTyp) shl 10) or WSM_POWER_SLP_EN;
end;

procedure WsmPowerOff(Pm1aCnt: Word; Qemu: Boolean);
var
  Plan: TWsmPowerPlan;
  Value: Word;
begin
  Plan := WsmPowerChoose(Pm1aCnt, Qemu);
  case Plan of
    ppAcpiS5:
      begin
        Value := WsmPowerS5Value(WSM_POWER_S5_TYP);
        asm
          mov dx, Pm1aCnt
          mov ax, Value
          out dx, ax
        end;
      end;
    ppQemuPort:
      begin
        Value := WSM_POWER_QEMU_VALUE;
        asm
          mov dx, WSM_POWER_QEMU_PORT
          mov ax, Value
          out dx, ax
        end;
      end;
  else
    { Нема чим вимикати — краще чекати, ніж вдавати, що вимкнули. }
  end;
end;

procedure WsmReboot;
var
  Cmd: Byte;
begin
  Cmd := WSM_REBOOT_CMD;
  { Скидання через контролер клавіатури: працює і в QEMU, і на
    справжньому залізі. }
  asm
    mov dx, WSM_REBOOT_PORT
    mov al, Cmd
    out dx, al
  end;
end;

end.
