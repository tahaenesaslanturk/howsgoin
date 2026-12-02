namespace HowsGoin;

internal static class Program
{
    private const string MutexName = @"Local\HowsGoin.SingleInstance";
    private const string ShowEventName = @"Local\HowsGoin.Show";

    [STAThread]
    private static void Main(string[] args)
    {
        // Tek örnek: ikinci kez açılırsa çalışan örneğin penceresini öne getir.
        using var mutex = new Mutex(true, MutexName, out var first);
        if (!first)
        {
            try { EventWaitHandle.OpenExisting(ShowEventName).Set(); } catch { }
            return;
        }
        using var showEvent = new EventWaitHandle(false, EventResetMode.AutoReset, ShowEventName);

        Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);

        var background = args.Contains("--background");
        var app = new AppController(background);

        var sync = SynchronizationContext.Current ?? new WindowsFormsSynchronizationContext();
        var listener = new Thread(() =>
        {
            while (showEvent.WaitOne()) sync.Post(_ => app.ShowWindow(), null);
        }) { IsBackground = true };
        listener.Start();

        Application.Run(app);
    }
}
