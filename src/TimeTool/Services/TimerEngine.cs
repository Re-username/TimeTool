namespace TimeTool.Services;

/// <summary>
/// Движок обратного отсчёта. Живёт в памяти приложения (singleton) — таймер продолжает
/// идти при переходе между вкладками и срабатывает, даже когда страница таймера закрыта.
/// Звук/уведомления выполняет подписчик (MainLayout), у него есть JS-интероп и трей.
/// </summary>
public sealed class TimerEngine
{
    private static readonly TimeSpan MaxTotal = new(999, 59, 59);

    private readonly object _gate = new();
    private DateTime _endAt;
    private bool _loopActive;

    public TimeSpan Total { get; private set; } = TimeSpan.FromMinutes(5);
    public TimeSpan Remaining { get; private set; } = TimeSpan.FromMinutes(5);
    public bool IsRunning { get; private set; }
    public bool IsPaused { get; private set; }
    public bool Finished { get; private set; }
    public string SoundPath { get; set; } = "";

    /// <summary>Периодическое обновление Remaining (100 мс) — подписывается страница для перерисовки.</summary>
    public event Action? Changed;

    /// <summary>Отсчёт дошёл до нуля (один раз на запуск).</summary>
    public event Action? Elapsed;

    /// <summary>Часы:минуты:секунды с общим числом часов (для таймеров от 24 часов — «25:00:00», а не «01:00:00»).</summary>
    public static string FormatClock(TimeSpan t)
    {
        if (t < TimeSpan.Zero)
            t = TimeSpan.Zero;
        return $"{(int)t.TotalHours:D2}:{t.Minutes:D2}:{t.Seconds:D2}";
    }

    /// <summary>Задаёт длительность. Не трогает идущий/поставленный на паузу таймер.</summary>
    public void Arm(TimeSpan total)
    {
        var changed = false;
        lock (_gate)
        {
            if (IsRunning || IsPaused)
                return;
            Total = total < TimeSpan.Zero ? TimeSpan.Zero : total > MaxTotal ? MaxTotal : total;
            Remaining = Total;
            Finished = false;
            changed = true;
        }
        if (changed)
            Changed?.Invoke();
    }

    public void Start()
    {
        var changed = false;
        lock (_gate)
        {
            if (!IsRunning && Total != TimeSpan.Zero)
            {
                Remaining = Total;
                IsPaused = false;
                Finished = false;
                IsRunning = true;
                _endAt = DateTime.Now + Total;
                EnsureLoopLocked();
                changed = true;
            }
        }
        if (changed)
            Changed?.Invoke();
    }

    public void Pause()
    {
        var changed = false;
        lock (_gate)
        {
            if (IsRunning)
            {
                Remaining = _endAt - DateTime.Now;
                if (Remaining < TimeSpan.Zero)
                    Remaining = TimeSpan.Zero;
                IsRunning = false;
                IsPaused = true;
                changed = true;
            }
        }
        if (changed)
            Changed?.Invoke();
    }

    public void Resume()
    {
        var changed = false;
        lock (_gate)
        {
            if (IsPaused && Remaining > TimeSpan.Zero)
            {
                IsPaused = false;
                IsRunning = true;
                _endAt = DateTime.Now + Remaining;
                EnsureLoopLocked();
                changed = true;
            }
        }
        if (changed)
            Changed?.Invoke();
    }

    public void Reset()
    {
        lock (_gate)
        {
            IsRunning = false;
            IsPaused = false;
            Finished = false;
            Remaining = Total;
        }
        Changed?.Invoke();
    }

    // Вызывается под _gate
    private void EnsureLoopLocked()
    {
        if (_loopActive)
            return;
        _loopActive = true;
        _ = Task.Run(LoopAsync);
    }

    private async Task LoopAsync()
    {
        try
        {
            while (true)
            {
                var finished = false;
                lock (_gate)
                {
                    if (!IsRunning)
                        break;
                    var left = _endAt - DateTime.Now;
                    Remaining = left < TimeSpan.Zero ? TimeSpan.Zero : left;
                    if (left <= TimeSpan.Zero)
                    {
                        Remaining = TimeSpan.Zero;
                        IsRunning = false;
                        Finished = true;
                        finished = true;
                    }
                }

                if (finished)
                    try { Elapsed?.Invoke(); } catch { }
                Changed?.Invoke();

                if (!finished)
                    await Task.Delay(100);
            }
        }
        finally
        {
            var restart = false;
            lock (_gate)
            {
                _loopActive = false;
                // Гонка Pause→Resume, пока старый цикл уже выходил: подхватываем запуск
                restart = IsRunning;
                if (restart)
                    EnsureLoopLocked();
            }
            Changed?.Invoke();
            _ = restart;
        }
    }
}
