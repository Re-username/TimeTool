#if WINDOWS
namespace TimeTool.Services;

/// <summary>
/// Один экземпляр TimeTool на сессию Windows: именованный мьютекс + событие активации.
/// Второй запуск не строит приложение (и не трогает общий localStorage/порт Rainmeter),
/// а поднимает окно уже работающего экземпляра и сразу выходит.
/// </summary>
public static class SingleInstance
{
    private const string MutexName = @"Local\TimeTool.SingleInstance";
    private const string ActivateEventName = @"Local\TimeTool.Activate";

    private static Mutex? _mutex;
    private static EventWaitHandle? _activateEvent;
    private static Thread? _listener;

    public static bool IsPrimary { get; private set; }

    /// <summary>
    /// Пытается стать единственным экземпляром. Если TimeTool уже запущен — сигналит ему
    /// «покажи окно» и возвращает false (вызывающий должен завершиться).
    /// </summary>
    public static bool TryAcquire()
    {
        try
        {
            _mutex = new Mutex(initiallyOwned: true, MutexName, out var createdNew);
            if (createdNew)
            {
                IsPrimary = true;
                _activateEvent = new EventWaitHandle(false, EventResetMode.ManualReset, ActivateEventName);
                return true;
            }

            SignalPrimary();
            return false;
        }
        catch
        {
            // Не смогли создать объекты синхронизации — не мешаем запуску приложения.
            IsPrimary = true;
            return true;
        }
    }

    /// <summary>Сообщает работающему экземпляру «покажи окно» (если он есть и слушает событие).</summary>
    public static void SignalPrimary()
    {
        try
        {
            using var ev = EventWaitHandle.OpenExisting(ActivateEventName);
            ev.Set();
        }
        catch { }
    }

    /// <summary>Фоновый поток основного экземпляра: ждёт сигнал активации и вызывает onActivate.</summary>
    public static void StartListener(Action onActivate)
    {
        if (!IsPrimary || _activateEvent is null || _listener is not null)
            return;

        var handle = _activateEvent;
        _listener = new Thread(() =>
        {
            try
            {
                while (true)
                {
                    if (!handle.WaitOne(500))
                        continue;
                    handle.Reset();
                    try { onActivate(); } catch { }
                }
            }
            catch { }
        })
        {
            IsBackground = true,
            Name = "TimeToolSingleInstance",
        };
        _listener.Start();
    }
}
#endif
