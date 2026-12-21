using Microsoft.JSInterop;

namespace TimeTool.Services;

public sealed class EventItem
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string Name { get; set; } = "";
    public DateTime Date { get; set; } = DateTime.Today.AddDays(7);
    public string Repeat { get; set; } = "none"; // none | daily | weekly | monthly | yearly
    public int RemindLeadMinutes { get; set; } // 0 — без предварительного напоминания, -1 — вовремя
    public string? SoundPath { get; set; } // кастомный звук напоминания (wav/mp3/ogg), пусто — стандартный
    public string WeekendShift { get; set; } = "none"; // none | friday | monday — перенос выпадения на выходные
    public string? Note { get; set; } // заметка к событию (редактируется)
}

/// <summary>События с повторяемостью + движок «умных» напоминаний.</summary>
public sealed class EventsStore
{
    private const string StorageKey = "timetool-events";
    private const string FiredKey = "timetool-events-fired";

    private readonly object _gate = new();
    private readonly List<EventItem> _events = new();
    private readonly HashSet<string> _fired = new();
    private readonly Queue<string> _firedOrder = new();
    private IJSRuntime? _js;
    private Task? _initTask;

    /// <summary>Снимок списка событий (безопасно читать из любого потока).</summary>
    public IReadOnlyList<EventItem> Events
    {
        get { lock (_gate) return _events.ToList(); }
    }

    public event Action? Changed;
    /// <summary>Предварительное напоминание (lead) — только если настроено у события.</summary>
    public event Action<EventItem, DateTime>? Remind;
    /// <summary>Событие наступило — сигналит ВСЕГДА, независимо от настройки напоминания.</summary>
    public event Action<EventItem, DateTime>? Occurred;

    /// <summary>
    /// Загружает события из localStorage один раз. Повторные/параллельные вызовы ждут
    /// одну и ту же загрузку, чтобы страница не начинала работать с пустым списком.
    /// </summary>
    public Task InitAsync(IJSRuntime js)
    {
        lock (_gate)
        {
            _initTask ??= InitCoreAsync(js);
            return _initTask;
        }
    }

    private async Task InitCoreAsync(IJSRuntime js)
    {
        _js = js;
        try
        {
            var json = await js.InvokeAsync<string?>("localStorage.getItem", StorageKey);
            if (!string.IsNullOrEmpty(json))
            {
                var list = System.Text.Json.JsonSerializer.Deserialize<List<EventItem>>(json);
                if (list is not null)
                    lock (_gate) _events.AddRange(list);
            }
            var fired = await js.InvokeAsync<string?>("localStorage.getItem", FiredKey);
            if (!string.IsNullOrEmpty(fired))
                foreach (var key in fired.Split('\n', StringSplitOptions.RemoveEmptyEntries))
                    MarkFired(key);
        }
        catch { }

        _ = ReminderLoop();
    }

    public async Task AddAsync(EventItem item)
    {
        lock (_gate) _events.Add(item);
        await SaveAsync();
        Changed?.Invoke();
    }

    public async Task RemoveAsync(string id)
    {
        lock (_gate) _events.RemoveAll(e => e.Id == id);
        await SaveAsync();
        Changed?.Invoke();
    }

    /// <summary>Обновляет поля события (редактирование, включая заметку).</summary>
    public async Task UpdateAsync(string id, Action<EventItem> mutate)
    {
        lock (_gate)
        {
            var e = _events.FirstOrDefault(x => x.Id == id);
            if (e is null)
                return;
            mutate(e);
        }
        await SaveAsync();
        Changed?.Invoke();
    }

    private async Task SaveAsync()
    {
        try
        {
            string json;
            lock (_gate) json = System.Text.Json.JsonSerializer.Serialize(_events);
            if (_js is not null)
                await _js.InvokeVoidAsync("localStorage.setItem", StorageKey, json);
        }
        catch { }
    }

    private async Task SaveFiredAsync()
    {
        try
        {
            string data;
            lock (_gate) data = string.Join('\n', _fired);
            if (_js is not null)
                await _js.InvokeVoidAsync("localStorage.setItem", FiredKey, data);
        }
        catch { }
    }

    /// <summary>Ближайшее наступление события относительно момента from.</summary>
    private static DateTime NextOccurrenceCore(EventItem e, DateTime from)
    {
        if (e.Repeat == "daily")
        {
            var c = from.Date + e.Date.TimeOfDay;
            return c <= from ? c.AddDays(1) : c;
        }
        if (e.Repeat == "weekly")
        {
            var c = from.Date + e.Date.TimeOfDay;
            while (c <= from || c.DayOfWeek != e.Date.DayOfWeek)
                c = c.AddDays(1);
            return c;
        }
        if (e.Repeat == "monthly")
        {
            // Кандидат — N-е число текущего месяца (с клампом по длине месяца).
            // Сравниваем именно с ним, а не с «28-м»: иначе события 29–31 чисел
            // пропускали бы текущий месяц, как только миновало 28-е.
            var month = new DateTime(from.Year, from.Month, 1, e.Date.Hour, e.Date.Minute, 0);
            var c = ClampDay(month, e.Date.Day);
            if (c <= from)
                c = ClampDay(month.AddMonths(1), e.Date.Day);
            return c;
        }
        if (e.Repeat == "yearly")
        {
            var year = new DateTime(from.Year, e.Date.Month, 1, e.Date.Hour, e.Date.Minute, 0);
            var c = ClampDay(year, e.Date.Day);
            if (c <= from)
                c = ClampDay(year.AddYears(1), e.Date.Day);
            return c;
        }
        return e.Date;
    }

    /// <summary>Ближайшее наступление с учётом переноса выходных (зп в сб/вс → пятница и т.п.).</summary>
    public static DateTime NextOccurrence(EventItem e, DateTime from)
    {
        var d = NextOccurrenceCore(e, from);
        if (e.WeekendShift is not ("friday" or "monday"))
            return d;

        if (e.Repeat == "none")
        {
            // Однократное событие: его фактическая дата — уже с переносом
            // (может быть в прошлом, если перенесённый день прошёл).
            return ApplyWeekendShift(d, e.WeekendShift);
        }

        // Повторяющееся: если перенос назад (на пятницу) оказался в прошлом,
        // берём следующее наступление и снова применяем перенос. Иначе после
        // пятницы отсчёт «прыгал» бы обратно на субботу.
        for (var i = 0; i < 400; i++)
        {
            var shifted = ApplyWeekendShift(d, e.WeekendShift);
            if (shifted > from)
                return shifted;
            var next = NextOccurrenceCore(e, d);
            if (next <= d)
                break;
            d = next;
        }
        return ApplyWeekendShift(d, e.WeekendShift);
    }

    /// <summary>
    /// Событие «наступило сейчас»: момент ближайшего наступления не более
    /// <paramref name="window"/> назад. Для повторяющихся событий учитывается
    /// предыдущее наступление (текущее уже «перекатилось» в будущее).
    /// </summary>
    public static bool IsHappening(EventItem e, DateTime now, TimeSpan? window = null)
    {
        window ??= TimeSpan.FromMinutes(2);
        var prev = NextOccurrence(e, now - window.Value - TimeSpan.FromSeconds(1));
        return prev <= now && now - prev <= window.Value;
    }

    /// <summary>Однократное событие, время которого прошло (для красного «просрочено»).</summary>
    public static bool IsOverdue(EventItem e, DateTime now)
        => e.Repeat == "none" && NextOccurrence(e, now) < now;

    private static DateTime ApplyWeekendShift(DateTime d, string mode) => mode switch
    {
        "friday" => d.DayOfWeek == DayOfWeek.Saturday ? d.AddDays(-1)
                  : d.DayOfWeek == DayOfWeek.Sunday ? d.AddDays(-2) : d,
        "monday" => d.DayOfWeek == DayOfWeek.Saturday ? d.AddDays(2)
                  : d.DayOfWeek == DayOfWeek.Sunday ? d.AddDays(1) : d,
        _ => d,
    };

    private static DateTime ClampDay(DateTime month, int preferredDay)
    {
        var day = Math.Min(preferredDay, DateTime.DaysInMonth(month.Year, month.Month));
        return new DateTime(month.Year, month.Month, day, month.Hour, month.Minute, 0);
    }

    /// <summary>Формат «осталось» без отрицательных значений: просроченное — «прошло … назад».</summary>
    public static string FormatLeft(TimeSpan left, out bool overdue)
    {
        overdue = left < TimeSpan.Zero;
        if (overdue)
            left = left.Negate();
        string s;
        if (left.TotalDays >= 1)
            s = $"{(int)left.TotalDays} д {(int)left.Hours} ч {left.Minutes} мин";
        else if (left.TotalHours >= 1)
            s = $"{(int)left.TotalHours} ч {left.Minutes} мин";
        else
            s = $"{(int)left.TotalMinutes} мин {left.Seconds} с";
        return overdue ? $"прошло {s} назад" : s;
    }

    /// <summary>
    /// Цикл напоминаний. Два независимых срабатывания на каждое наступление:
    /// «due» — в момент события (ВСЕГДА, вне зависимости от настроек) и
    /// «lead» — заранее (только если RemindLeadMinutes &gt; 0).
    /// Пропущенные (приложение было закрыто) показываются при запуске — окно сутки.
    /// Ключи _fired: "{id}:{тики наступления}:due|lead" — формат совместим с прежними версиями.
    /// </summary>
    private async Task ReminderLoop()
    {
        var missedWindow = TimeSpan.FromHours(24);
        while (true)
        {
            try
            {
                var now = DateTime.Now;
                List<EventItem> snapshot;
                lock (_gate) snapshot = _events.ToList();

                foreach (var e in snapshot)
                {
                    // 1) «Наступило» — всегда. Ищем наступление, которое уже произошло
                    //    (не раньше missedWindow назад). Для повторяющихся событий
                    //    NextOccurrence(e, now) уже указывает на следующий период,
                    //    поэтому берём срез «на missedWindow назад» и находим прошедшее.
                    var occ = NextOccurrence(e, now - missedWindow - TimeSpan.FromSeconds(1));
                    if (occ <= now && now - occ <= missedWindow)
                    {
                        var dueKey = $"{e.Id}:{occ.Ticks}:due";
                        if (!IsFired(dueKey))
                        {
                            // Совместимость со старыми данными: прежняя версия для
                            // однократного события с переносом выходных писала ключ
                            // по исходной (неперенесённой) дате — не шлём дубль.
                            var legacyKey = $"{e.Id}:{e.Date.Ticks}:due";
                            if (e.Repeat == "none" && legacyKey != dueKey && IsFired(legacyKey))
                            {
                                MarkFired(dueKey);
                            }
                            else
                            {
                                MarkFired(dueKey);
                                _ = SaveFiredAsync();
                                Occurred?.Invoke(e, occ);
                            }
                        }
                    }

                    // «вовремя» (-1) отдельно не шлём: его роль уже выполняет сигнал
                    // «наступило» выше (иначе были бы двойные баннер/звук/toast).
                    if (e.RemindLeadMinutes <= 0)
                        continue;

                    // 2) Предварительное напоминание (lead) — до ближайшего будущего наступления.
                    var next = NextOccurrence(e, now);
                    var lead = TimeSpan.FromMinutes(e.RemindLeadMinutes);
                    if (next - now > lead || now - next > missedWindow)
                        continue;

                    var leadKey = $"{e.Id}:{next.Ticks}:lead";
                    if (IsFired(leadKey))
                        continue;
                    MarkFired(leadKey);
                    _ = SaveFiredAsync();
                    Remind?.Invoke(e, next);
                }
            }
            catch { }
            await Task.Delay(20_000);
        }
    }

    private bool IsFired(string key)
    {
        lock (_gate) return _fired.Contains(key);
    }

    private void MarkFired(string key)
    {
        lock (_gate)
        {
            if (_fired.Add(key))
                _firedOrder.Enqueue(key);
            TrimFiredLocked();
        }
    }

    /// <summary>Оставляем не больше 500 последних срабатываний (очередь хранит порядок добавления).</summary>
    private void TrimFiredLocked()
    {
        while (_fired.Count > 500 && _firedOrder.Count > 0)
            _fired.Remove(_firedOrder.Dequeue());
    }
}
