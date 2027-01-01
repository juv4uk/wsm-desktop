{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Проєкт пакета-драйвера xHCI (ADR 0050, крок 4: драйвер як окремий пакет
  покоління Базара). Це найменший вхід збірки: програма, яка спирається на
  драйвер ядра wsm.kernel_xhci (kernel/src/wsm.kernel_xhci.pas).

  Чесний стан: сам модуль драйвера лежить у дереві ядра (kernel/src, kernel/,
  ui/src), а bazar build компілює пакет лише з його власної теки джерел
  (-Fu теки пакета). Тому ця збірка відмовляє з причиною
  «Can't find unit wsm.kernel_xhci», а не вдає успіх. Щоб драйвер справді
  збирався окремим пакетом, його модулі мають переїхати в цю теку (або збірка
  пакета має брати теки одиниць із needs.N) — це наступний крок, не цей.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program xhci;

uses
  wsm.kernel_xhci;

begin
  WriteLn('xhci: драйвер xHCI (пакет xhci-0.1.0)');
end.
