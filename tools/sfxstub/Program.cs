using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Threading;

// Однофайловый лаунчер TimeTool: извлекает встроенный zip в %LOCALAPPDATA%\TimeTool\App
// (один раз на версию) и запускает приложение. Требует только .NET Framework 4.7.2+ (встроен в Windows 10/11).
// Данные пользователя (папка TimeTool.exe.WebView2 с событиями и настройками) не входят в zip
// и при обновлении не удаляются.
namespace SfxStub;

internal static class Program
{
    private const string Version = "1.5.0";
    private const string ActivateEventName = @"Local\TimeTool.Activate";
    private const string StubMutexName = @"Local\TimeTool.SfxStub";

    [STAThread]
    private static void Main()
    {
        Mutex? stubMutex = null;
        var haveStubMutex = false;
        try
        {
            var root = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "TimeTool", "App");
            var marker = Path.Combine(root, "version.txt");
            var app = Path.Combine(root, "TimeTool.exe");

            var sameVersion = File.Exists(marker) &&
                              string.Equals(File.ReadAllText(marker).Trim(), Version, StringComparison.Ordinal);

            // Уже запущенный TimeTool: не распаковываем поверх работающих файлов
            // (иначе IOException на занятых DLL) и не плодим второй экземпляр.
            if (IsAppRunningFrom(app))
            {
                if (sameVersion)
                {
                    // та же версия — просто просим работающий экземпляр показать окно
                    if (TrySignalActivate())
                        return;
                    Process.Start(new ProcessStartInfo(app) { UseShellExecute = true });
                    return;
                }

                System.Windows.Forms.MessageBox.Show(
                    "TimeTool уже запущен (запущена другая версия).\n\n" +
                    "Закройте его через значок в трее → «Выход» и запустите этот файл снова — " +
                    "новая версия установится с сохранением событий и настроек.",
                    "TimeTool", System.Windows.Forms.MessageBoxButtons.OK,
                    System.Windows.Forms.MessageBoxIcon.Information);
                return;
            }

            // Защита от одновременной распаковки двумя запущенными лаунчерами
            try
            {
                stubMutex = new Mutex(false, StubMutexName);
                try { haveStubMutex = stubMutex.WaitOne(TimeSpan.FromSeconds(30)); }
                catch (AbandonedMutexException) { haveStubMutex = true; }
            }
            catch { haveStubMutex = false; }
            if (stubMutex != null && !haveStubMutex)
            {
                System.Windows.Forms.MessageBox.Show(
                    "TimeTool уже устанавливается другим запуском. Подождите немного и повторите.",
                    "TimeTool", System.Windows.Forms.MessageBoxButtons.OK,
                    System.Windows.Forms.MessageBoxIcon.Information);
                return;
            }

            if (!sameVersion)
            {
                Extract(root);
                Directory.CreateDirectory(root);
                // маркер версии пишем последним: при сбое распаковки следующий запуск повторит её
                File.WriteAllText(marker, Version);
            }

            Process.Start(new ProcessStartInfo(app) { UseShellExecute = true });
        }
        catch (Exception ex)
        {
            Log(ex);
            System.Windows.Forms.MessageBox.Show(
                "Не удалось запустить TimeTool:\n" + ex.Message,
                "TimeTool", System.Windows.Forms.MessageBoxButtons.OK,
                System.Windows.Forms.MessageBoxIcon.Error);
        }
        finally
        {
            try { if (stubMutex != null && haveStubMutex) stubMutex.ReleaseMutex(); } catch { }
            try { stubMutex?.Dispose(); } catch { }
        }
    }

    /// <summary>Запущен ли уже TimeTool.exe именно из папки приложения.</summary>
    private static bool IsAppRunningFrom(string appPath)
    {
        try
        {
            foreach (var p in Process.GetProcessesByName("TimeTool"))
            {
                try
                {
                    var file = p.MainModule?.FileName;
                    if (!string.IsNullOrEmpty(file) &&
                        string.Equals(Path.GetFullPath(file), Path.GetFullPath(appPath), StringComparison.OrdinalIgnoreCase))
                        return true;
                }
                catch { }
                finally { try { p.Dispose(); } catch { } }
            }
        }
        catch { }
        return false;
    }

    /// <summary>Сигнал работающему экземпляру «покажи окно» (SingleInstance в приложении).</summary>
    private static bool TrySignalActivate()
    {
        try
        {
            using (var ev = EventWaitHandle.OpenExisting(ActivateEventName))
            {
                ev.Set();
                return true;
            }
        }
        catch
        {
            return false;
        }
    }

    private static void Log(Exception ex)
    {
        try
        {
            var dir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "TimeTool");
            Directory.CreateDirectory(dir);
            File.AppendAllText(Path.Combine(dir, "sfx.log"),
                $"{DateTime.Now:yyyy-MM-dd HH:mm:ss} {ex}{Environment.NewLine}");
        }
        catch { }
    }

    private static void Extract(string root)
    {
        var rootFull = Path.GetFullPath(root);
        var rootPrefix = rootFull.TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar;

        var asm = Assembly.GetExecutingAssembly();
        using var rs = asm.GetManifestResourceStream("app.zip")
            ?? throw new InvalidOperationException("app.zip не найден в ресурсах");
        using var zip = new ZipArchive(rs, ZipArchiveMode.Read);

        foreach (var entry in zip.Entries)
        {
            if (string.IsNullOrEmpty(entry.Name))
                continue; // каталог
            var dest = Path.GetFullPath(Path.Combine(rootFull, entry.FullName.Replace('/', Path.DirectorySeparatorChar)));
            if (!dest.StartsWith(rootPrefix, StringComparison.OrdinalIgnoreCase))
                continue; // защита от zip-slip (включая «AppEvil»-префиксы)
            Directory.CreateDirectory(Path.GetDirectoryName(dest)!);
            entry.ExtractToFile(dest, overwrite: true);
        }
    }
}
