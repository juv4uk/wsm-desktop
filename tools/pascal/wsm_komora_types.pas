{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  "Комора": усі структури на диску (ADR 0044, docs/KOMORA-FORMAT.md).

  Це ЄДИНЕ місце, де описано формат: ядро, хостовий інструмент і самотест беруть
  типи звідси, тож специфікація не може розійтися з кодом. Модуль без SysUtils і без
  купи: його можна підключати у freestanding-ядро. Хешування й розбір окремо (P1).

  Порядок байтів на диску: little-endian. Поточні цілі формату - x86-64 і wasm32,
  обидві little-endian. Big-endian цілі не підтримуються; відповідність байтів
  перевіряє самотест на цільовому компіляторі. Умовної компіляції в модулі немає:
  самотест перевіряє фактичне LE-подання полів у native-збірці; нова ціль має запускати його окремо.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{$packrecords 1}

unit wsm_komora_types;

interface

uses
  wsm_sha256;

const
  KmBlockSize = 4096;
  KmBlockShift = 12;
  KmHashSize = 32;                 { SHA-256 }
  KmFormatVersion = 1;

  { Мітки (label): чотири копії, кожна 16 блоків = 128 слотів по 512 байтів. }
  KmLabelBlocks = 16;
  KmSlotSize = 512;
  KmSlotsPerLabel = 128;
  KmSlotsPerBlock = 8;
  KmFirstDataBlock = 32;           { 2 мітки на початку }
  KmTailReservedBlocks = 32;       { 2 мітки в кінці }
  KmMinTotalBlocks = 256;

  { Вузол дерева хешів: 4096 / 32 }
  KmHashFanout = 128;

  KmDirEntrySize = 256;
  KmDirHeaderSize = 256;
  KmMaxNameLen = 187;
  KmFileHeaderSize = 256;
  KmMaxInlineBytes = KmBlockSize - KmFileHeaderSize;   { 3840 }
  KmIndexHeaderSize = 64;
  KmIndexEntrySize = 96;
  KmRingRecordSize = 128;
  KmMaxTreeLevels = 8;
  KmMaxInlineSymlink = KmMaxInlineBytes;
  KmIndexCapacity = (KmBlockSize - KmIndexHeaderSize) div KmIndexEntrySize;   { 42 }

  { Вид об'єкта (TKmBlockPtr.Kind, TKmDirEntry.Kind) }
  KmKindNone = 0;
  KmKindDir = 1;
  KmKindFile = 2;
  KmKindSymlink = 3;
  KmKindTable = 4;
  KmKindIndex = 5;
  KmKindHashTree = 6;
  KmKindRings = 7;

  { TKmBlockPtr.Flags }
  KmPtrMerkle = 1;                 { хеш це корінь дерева Меркла по 4 КіБ }
  KmPtrInline = 2;                 { вміст усередині заголовка }

  { TKmDirEntry.Mode, TKmFileHeader.Mode }
  KmModeExec = 1;

  KmSlotMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('O'),
    Ord('R'), Ord('A'), Ord('0'), Ord('0'));
  KmDirMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('D'),
    Ord('I'), Ord('R'), Ord('0'), Ord('1'));
  KmFileMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('F'),
    Ord('I'), Ord('L'), Ord('E'), Ord('1'));
  KmTableMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('T'),
    Ord('A'), Ord('B'), Ord('L'), Ord('1'));
  KmIndexMagic: array[0..7] of Byte = (Ord('K'), Ord('O'), Ord('M'), Ord('I'),
    Ord('D'), Ord('X'), Ord('0'), Ord('1'));

type
  TKmHash = TSha256Digest;

  { Вказівник описує екстент і очікуваний хеш. Хеш перевіряє цілісність
    щодо обраного кореня, але не автентифікує його автора й не надає права доступу.
    Авторизація належить окремій політиці системи. 64 байти. }
  TKmBlockPtr = packed record
    Offset: QWord;                 {  0: номер блока (4 КіБ) початку екстента }
    Length: LongWord;              {  8: довжина вмісту в байтах }
    Kind: Byte;                    { 12: KmKind* }
    Flags: Byte;                   { 13: KmPtr* }
    Level: Byte;                   { 14: висота піддерева (для індексу) }
    Reserved: Byte;                { 15: нуль }
    Birth: QWord;                  { 16: покоління, у якому записано }
    Hash: TKmHash;                 { 24: SHA-256 вмісту або корінь Меркла }
    Reserved2: QWord;              { 56: нуль }
  end;                             { 64 }

  { Слот кореня покоління: логічний запис 512 байтів; атомарність фізичного запису
    не гарантується форматом. Читач мусить відкинути слот із хибним хешем. }
  TKmSlot = packed record
    Magic: array[0..7] of Byte;    {   0 }
    Version: LongWord;             {   8 }
    BlockShift: LongWord;          {  12: 12 }
    Generation: QWord;             {  16 }
    TotalBlocks: QWord;            {  24 }
    NextFree: QWord;               {  32: аллокатор-лічильник }
    Timestamp: QWord;              {  40: 0 для відтворюваних образів }
    IndexRoot: TKmBlockPtr;        {  48: індекс пакетів }
    RingsRoot: TKmBlockPtr;        { 112: таблиця кілець (поколінь) }
    VolumeId: array[0..15] of Byte; { 176 }
    Reserved: array[0..287] of Byte; { 192: нулі }
    Hash: TKmHash;                 { 480: SHA-256 від байтів 0..479 }
  end;                             { 512 }

  { Запис теки: 256 байтів, теки відсортовані за байтами імені. }
  TKmDirEntry = packed record
    Child: TKmBlockPtr;            {  0 }
    Kind: Byte;                    { 64 }
    Mode: Byte;                    { 65: KmModeExec }
    NameLen: Byte;                 { 66: 1..187 }
    Reserved: Byte;                { 67: нуль }
    Name: array[0..KmMaxNameLen] of Byte; { 68..255 }
  end;                             { 256 }

  TKmDirHeader = packed record
    Magic: array[0..7] of Byte;    {  0 }
    Count: LongWord;               {  8 }
    Reserved: LongWord;            { 12 }
    Padding: array[0..239] of Byte; { 16: нулі }
  end;                             { 256 }

  { Заголовок файла або символьного посилання (початок блока; вбудований вміст
    іде з зміщення 256 цього ж блока, до 3840 байтів). }
  TKmFileHeader = packed record
    Magic: array[0..7] of Byte;    {  0 }
    Size: QWord;                   {  8: байтів вмісту }
    Mode: Byte;                    { 16 }
    Flags: Byte;                   { 17: KmPtrInline }
    Reserved: array[0..5] of Byte; { 18 }
    DataBlock: QWord;              { 24: початок безперервного екстента даних, 4 КіБ вирівняно }
    DataBlocks: QWord;             { 32 }
    TreeBlock: QWord;              { 40: початок хешів-листків (рівні знизу вгору) }
    TreeLevels: LongWord;          { 48 }
    Reserved2: LongWord;           { 52 }
    Padding: array[0..199] of Byte; { 56: нулі }
  end;                             { 256 }

  { Типізована таблиця: масив записів Pascal фіксованого розміру. }
  TKmTableHeader = packed record
    Magic: array[0..7] of Byte;    {  0 }
    RecordSize: LongWord;          {  8 }
    Reserved: LongWord;            { 12 }
    RecordCount: QWord;            { 16 }
    TypeFingerprint: TKmHash;      { 24: SHA-256 від опису полів і SizeOf }
    DataBlock: QWord;              { 56 }
    DataBlocks: QWord;             { 64 }
    TreeBlock: QWord;              { 72 }
    TreeLevels: LongWord;          { 80 }
    Padding: array[0..171] of Byte; { 84: нулі }
  end;                             { 256 }

  { Запис таблиці кілець (поколінь): 128 байтів. }
  TKmRingRecord = packed record
    Generation: QWord;             {  0 }
    Timestamp: QWord;              {  8: 0 для відтворюваних образів }
    IndexRoot: TKmBlockPtr;        { 16: корінь індексу цього покоління }
    Name: array[0..31] of Byte;    { 80: UTF-8, добито нулями }
    Reserved: array[0..15] of Byte; { 112: нулі }
  end;                             { 128 }

  { Вузол індексу пакетів (COW B+дерево, ключ фіксований 32 байти). }
  TKmIndexHeader = packed record
    Magic: array[0..7] of Byte;    {  0 }
    Level: Byte;                   {  8: 0 = листок }
    Reserved: Byte;                {  9 }
    Count: Word;                   { 10 }
    Reserved2: LongWord;           { 12 }
    Padding: array[0..47] of Byte; { 16: нулі }
  end;                             { 64 }

  TKmIndexEntry = packed record
    Key: TKmHash;                  {  0: хеш NAR пакета (у вузлах глибше, найменший ключ піддерева) }
    Ptr: TKmBlockPtr;              { 32: коренева тека пакета або дочірній вузол }
  end;                             { 96 }

implementation

end.
