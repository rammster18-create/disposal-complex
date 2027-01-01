*English first, русский текст ниже.*

A train came back to its depot with leftovers: the customer had no room, the order changed, somebody mixed the cargo. LTN only shows a warning and may send this train out again, so the leftovers travel to the next customer. Cybersyn keeps the train in its depot until somebody empties it.

The **Disposal Complex** takes care of it. The plant finds trains with leftovers, calls them, unloads them, burns the cargo and sends them home. Nothing has to be sorted by hand.

![Overview](https://raw.githubusercontent.com/Kanrisus/Factorio_mods-vibecoded/main/media/disposal-01-overview.gif)

## How it works

1. A train with leftovers arrives at its LTN or Cybersyn depot.
2. It gets a temporary stop at the complex. Its own schedule stays as it was.
3. Cranes take out the solids, pumps take out the fluids.
4. The empty train goes home and takes orders again. The cargo is burned.

**Two cranes unload the train at once:** each one takes its half.

![Cranes](https://raw.githubusercontent.com/Kanrisus/Factorio_mods-vibecoded/main/media/disposal-02-cranes.gif)

**Fluids and gases:** a hose runs from the nearest pump, its bands have the color of the fluid.

![Pumps](https://raw.githubusercontent.com/Kanrisus/Factorio_mods-vibecoded/main/media/disposal-03-pumps.gif)

**The loader feeds the furnaces.** A furnace door opens only when the loader comes.

![Furnace at night](https://raw.githubusercontent.com/Kanrisus/Factorio_mods-vibecoded/main/media/disposal-04-night-furnace.gif)

*The clips are rendered from the mod's own graphics and from movements recorded in a running game. The trains in them are drawn for the clips.*

## Three tracks

| Track | Takes |
|---|---|
| 1. Solids | solid cargo and mixed trains |
| 2. Fluids | trains with fluids and gases only |
| 3. Fuel | fuel for the plant, ordered by itself through LTN or Cybersyn |

On tracks 1 and 2 one more train can wait inside while the first is unloaded.

## Building it

- The plant is big: **160 × 132 tiles** of flat ground without water, trees and buildings. It cannot be rotated.
- One gate in, one gate out, both at the bottom edge. The window switches which side is the entry.
- Trains may have up to 6 vehicles, 43 tiles in length.
- Choose a fuel in the window. **Without fuel no trains are called.**
- Fuel can come by train, by robots, by inserters into the blue hatch or by a pipe at the fence.
- The technology comes after LTN or Cybersyn.

## The window

- What is burning now, how much is in the stores, how long the fuel will last.
- Fuel: which one, how much to keep, when to order.
- Station names, network IDs and priority for each track.
- **Do not burn:** items and fluids that must never be burned. A train that carries them stays in its depot.
- A log of the last 50 trains and optional messages in the chat.

Leftovers that are a fuel themselves go to the fuel store first.

## Map settings

Burning speed, size of the stores, fuel use and **pollution**. The plant pollutes a lot by default: about 2700 a minute at 100 items a second. Set the multiplier to 1 for the level of the Pyanodon burner or to 0 for none.

## Good to know

- LTN or Cybersyn is needed, otherwise there is nobody to call. If you have both, choose one of them in the window.
- Works with and without Pyanodon.
- **Underground Train Depot:** trains are called while they are still on the surface. If the plant has no room at that moment, the train goes down with its cargo and has to be emptied by hand. The chat and the log tell you about it.
- **Electric trains** (Electric Traction for Py): bring the overhead line up to both gates and keep some fuel in the locomotive. Without charge and fuel it can stop inside and block the entry.
- Nothing of the burned cargo comes back, there is no ash.
- The window and the messages are in English and Russian.

Found a bug or have an idea? Write in the Discussion tab, please. Multiplayer with several players has not been tested much yet, so reports about desyncs are welcome.

---

# Утилизационный комплекс

Поезд вернулся в депо с остатком груза: у получателя не хватило места, заказ изменился, кто-то перепутал груз. LTN только показывает предупреждение и может снова отправить такой поезд с заказом, и остаток поедет к следующему получателю. Cybersyn держит поезд в депо, пока его не разгрузят.

**Утилизационный комплекс** решает это сам. Завод находит поезда с остатками, вызывает их, разгружает, сжигает груз и отправляет домой. Разбирать ничего вручную не нужно.

![Завод целиком](https://raw.githubusercontent.com/Kanrisus/Factorio_mods-vibecoded/main/media/disposal-01-overview.gif)

## Как это работает

1. Поезд с остатком приходит в своё депо LTN или Cybersyn.
2. Он получает временную остановку в комплексе. Его собственное расписание не меняется.
3. Краны забирают сухой груз, насосы откачивают жидкость.
4. Пустой поезд едет домой и снова берёт заказы. Груз сгорает.

**Состав разгружают сразу два крана:** каждый берёт свою половину.

![Краны](https://raw.githubusercontent.com/Kanrisus/Factorio_mods-vibecoded/main/media/disposal-02-cranes.gif)

**Жидкости и газы:** шланг идёт от ближайшего насоса, полосы на нём окрашены в цвет жидкости.

![Насосы](https://raw.githubusercontent.com/Kanrisus/Factorio_mods-vibecoded/main/media/disposal-03-pumps.gif)

**Погрузчик кормит печи.** Дверца печи открывается, только когда он подъезжает.

![Печь ночью](https://raw.githubusercontent.com/Kanrisus/Factorio_mods-vibecoded/main/media/disposal-04-night-furnace.gif)

*Ролики собраны из графики мода и движений, записанных в работающей игре. Поезда нарисованы специально для роликов.*

## Три пути

| Путь | Что принимает |
|---|---|
| 1. Сухое | твёрдый груз и смешанные составы |
| 2. Жидкое | составы только с жидкостями и газами |
| 3. Топливо | топливо для завода, комплекс заказывает его сам через LTN или Cybersyn |

На путях 1 и 2 ещё один поезд может ждать внутри, пока разгружают первый.

## Как поставить

- Завод большой: нужна ровная площадка **160 × 132 клетки** без воды, деревьев и построек. Поворачивать его нельзя.
- Один въезд и один выезд, оба на нижней стороне. С какой стороны въезд, выбирается в окне.
- Составы до 6 единиц, длина до 43 клеток.
- Выберите в окне топливо. **Без топлива поезда не вызываются.**
- Топливо можно подвезти поездом, дронами, манипуляторами в синий люк или трубой у забора.
- Исследование открывается после LTN или Cybersyn.

## Окно

- Что горит сейчас, сколько на складах, на сколько хватит топлива.
- Топливо: какое, сколько держать, когда заказывать.
- Названия станций, номера сетей и приоритет для каждого пути.
- **Не сжигать:** предметы и жидкости, которые жечь нельзя. Поезд с ними останется в депо.
- Журнал последних 50 поездов и сообщения в чат, их можно отключить.

Остатки, которые сами годятся как топливо, сначала идут на склад топлива.

## Настройки карты

Скорость сжигания, размер складов, расход топлива и **загрязнение**. По умолчанию завод загрязняет сильно: около 2700 в минуту при 100 предметах в секунду. Множитель 1 даёт уровень печи Pyanodon, 0 отключает загрязнение.

## Полезно знать

- Нужен LTN или Cybersyn, иначе вызывать некого. Если стоят оба, выберите один из них в окне.
- Работает с Pyanodon и без него.
- **Подземное депо (Underground Train Depot):** поезд вызывается, пока он ещё наверху. Если в этот момент на заводе нет места, поезд уедет вниз с грузом, и разгрузить его придётся вручную. Об этом сообщат чат и журнал.
- **Электровозы (Electric Traction for Py):** доведите контактную сеть до обоих ворот и держите в локомотиве немного топлива. Без заряда и топлива он может встать внутри и закрыть въезд.
- От сожжённого груза ничего не остаётся, золы нет.
- Окно и сообщения на русском и английском.

Нашли ошибку или есть идея? Напишите в раздел Discussion. Мультиплеер с несколькими игроками проверен мало, поэтому сообщения о рассинхронизации особенно пригодятся.
