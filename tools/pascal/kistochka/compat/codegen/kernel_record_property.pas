{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Секції видимості й read-only властивості в записі (advancedrecords).

  Стіна самозбірки: `kernel/wsm_dma.pas:30-41` описує `TDmaPageProof` як
  `record private F... public property X: T read F; end`. Парсер Кісточки
  не знав ні маркерів секцій, ні `property`: слово було забороненою
  лексемою, а `private` з'їдалося як ім'я поля й падало на двокрапці
  (`peUnexpectedToken` на наступному полі). Через це не розбирався
  `wsm_dma.pas`, а на нього спираються `wsm.kernel_ahci`,
  `wsm.kernel_virtio`, `wsm.kernel_nvme` і `wsm.kernel_hw`.

  Що перевіряється:

  - `private`/`public` — маркери, які не змінюють ні розкладки, ні
    видимості: поле, оголошене в `private`, і далі видно ззовні запису
    (у FPC `private` в записі діє в межах модуля, і саме на цьому
    тримається `wsm_dma.pas`), а секції можуть чергуватися;
  - `property X: T read F;` читає те саме місце, що й поле `F`, для
    `QWord`, `LongWord`, `Byte` і `Boolean`;
  - `SizeOf` запису з властивостями той самий, що без них: властивість не
    займає місця в розкладці й не зсуває поля;
  - `Ord(P.Valid)` дає те саме, що `Ord(P.FValid)`.

  Межа: запис через властивість — окрема відмова
  (`refuse_record_property_write`), бо `write`/`index`/`default` і
  getter-функція вимагають методів у записі, яких у підмножині немає. }
{$mode objfpc}{$H-}{$Q-}{$R-}{$modeswitch advancedrecords}{$CODEPAGE UTF8}
program kernel_record_property;

type
  TDmaProof = record
  private
    FVirtualBase: QWord;
    FByteLength: LongWord;
    FTag: Byte;
    FValid: Boolean;
  public
    property VirtualBase: QWord read FVirtualBase;
    property ByteLength: LongWord read FByteLength;
    property Tag: Byte read FTag;
    property Valid: Boolean read FValid;
  end;

  { Другий запис: секції в кілька шарів, і жодна з них не звужує доступ
    ззовні. `protected`, `published` і `strict private` тут навмисно не
    вживаються: FPC перші два в записах не приймає, а третій ховає поле від
    модуля, чого Кісточка не моделює - вона на них відмовляє. }
  TMixed = record
  private
    FKind: LongWord;
  public
    FDepth: Byte;
  private
    FExtra: Byte;
  public
    property Kind: LongWord read FKind;
    property Depth: Byte read FDepth;
  end;

procedure Show(const Proof: TDmaProof);
begin
  WriteLn(Proof.VirtualBase, ' ', Proof.ByteLength, ' ', Proof.Tag, ' ',
    Ord(Proof.Valid));
end;

var
  Proof: TDmaProof;
  Mixed: TMixed;
begin
  { private-поле пишеться ззовні запису: видимість не звужується. }
  Proof.FVirtualBase := 4096;
  Proof.FByteLength := 512;
  Proof.FTag := 7;
  Proof.FValid := True;
  Show(Proof);
  WriteLn(Proof.VirtualBase, ' ', Proof.FVirtualBase);
  if Proof.VirtualBase <> Proof.FVirtualBase then Halt(1);
  if Ord(Proof.Valid) <> 1 then Halt(2);

  Mixed.FKind := 3;
  Mixed.FDepth := 9;
  Mixed.FExtra := 4;
  WriteLn(Mixed.Kind, ' ', Mixed.Depth);
  if Mixed.Kind <> 3 then Halt(3);
  if Mixed.Depth <> 9 then Halt(4);

  WriteLn(SizeOf(TDmaProof), ' ', SizeOf(TMixed));
end.
