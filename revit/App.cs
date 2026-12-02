// Steve AI MCP Connect for Revit: external application that opens a named pipe for the Steve CAD MCP server.
// Revit's API only runs on Revit's own thread, so every request is handed to an ExternalEvent handler.
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Pipes;
using System.Text;
using System.Threading;
using Autodesk.Revit.UI;

namespace SteveRevit
{
    public class App : IExternalApplication
    {
        internal static string Version = "";
        internal static string PipeName = "";
        static ExternalEvent _event;
        static Handler _handler;
        static Thread _thread;
        static volatile bool _stop;
        static readonly object Gate = new object();

        public Result OnStartup(UIControlledApplication a)
        {
            try
            {
                Version = a.ControlledApplication.VersionNumber;
                PipeName = "steve-revit-" + Process.GetCurrentProcess().Id;
                _handler = new Handler();
                _event = ExternalEvent.Create(_handler);
                _thread = new Thread(Serve) { IsBackground = true, Name = "SteveRevitPipe" };
                _thread.Start();
                return Result.Succeeded;
            }
            catch (Exception e)
            {
                TaskDialog.Show("Steve AI MCP Connect", "Không khởi động được cầu nối Revit: " + e.Message);
                return Result.Failed;
            }
        }

        public Result OnShutdown(UIControlledApplication a)
        {
            _stop = true;
            try { using (var c = new NamedPipeClientStream(".", PipeName, PipeDirection.InOut)) c.Connect(200); } catch { }
            return Result.Succeeded;
        }

        class Job
        {
            public string Tool; public Dictionary<string, object> Args;
            public ManualResetEventSlim Done = new ManualResetEventSlim(false);
            public object Result; public string Error;
            public volatile bool Cancelled, Started;
        }

        class Handler : IExternalEventHandler
        {
            public readonly ConcurrentQueue<Job> Queue = new ConcurrentQueue<Job>();
            public void Execute(UIApplication ui)
            {
                Job j;
                while (Queue.TryDequeue(out j))
                {
                    if (j.Cancelled) { j.Done.Set(); continue; }
                    j.Started = true;
                    try { j.Result = Tools.Run(j.Tool, j.Args, ui); }
                    catch (UserError e) { j.Error = e.Message; }
                    catch (Exception e) { j.Error = e.GetType().Name + ": " + e.Message; }
                    j.Done.Set();
                }
            }
            public string GetName() { return "Steve AI MCP Connect"; }
        }

        static void Serve()
        {
            // CurrentUserOnly (0x20000000): only the same Windows user can open the pipe
            var opt = PipeOptions.Asynchronous | (PipeOptions)0x20000000;
            while (!_stop)
            {
                try
                {
                    using (var s = new NamedPipeServerStream(PipeName, PipeDirection.InOut, 1, PipeTransmissionMode.Byte, opt))
                    {
                        s.WaitForConnection();
                        if (_stop) break;
                        var enc = new UTF8Encoding(false);
                        var rd = new StreamReader(s, enc);
                        string line = rd.ReadLine();
                        string reply = Handle(line);
                        var bytes = enc.GetBytes(reply + "\n");
                        s.Write(bytes, 0, bytes.Length);
                        s.Flush();
                        try { s.WaitForPipeDrain(); } catch { }
                    }
                }
                catch (Exception) { Thread.Sleep(200); }
            }
        }

        static string Handle(string line)
        {
            var res = new Dictionary<string, object>();
            try
            {
                var req = (Dictionary<string, object>)Json.Parse(line);
                string tool = req.ContainsKey("tool") ? Convert.ToString(req["tool"]) : "";
                var args = req.ContainsKey("args") ? req["args"] as Dictionary<string, object> : null;
                if (args == null) args = new Dictionary<string, object>();
                double timeout = req.ContainsKey("timeout") && req["timeout"] is double ? (double)req["timeout"] : 60;
                if (tool == "ping")
                {
                    res["ok"] = true;
                    res["result"] = new Dictionary<string, object> {
                        { "pid", Process.GetCurrentProcess().Id }, { "revit", Version }, { "addin", "1" } };
                    return Json.Write(res);
                }
                lock (Gate)
                {
                    var job = new Job { Tool = tool, Args = args };
                    _handler.Queue.Enqueue(job);
                    _event.Raise();
                    if (!job.Done.Wait(TimeSpan.FromSeconds(timeout)))
                    {
                        job.Cancelled = true;
                        res["ok"] = false;
                        res["error"] = job.Started
                            ? "Revit chưa làm xong trong " + timeout + " giây (lệnh vẫn đang chạy)."
                            : "Revit không nhận lệnh trong " + timeout + " giây. Có thể Revit đang bị hộp thoại chặn, đang ở chế độ sửa (vẽ, chọn) hoặc đang tính toán. Nhờ người dùng đóng hộp thoại / thoát lệnh đang chạy rồi thử lại.";
                        return Json.Write(res);
                    }
                    if (job.Error != null) { res["ok"] = false; res["error"] = job.Error; }
                    else { res["ok"] = true; res["result"] = job.Result; }
                }
            }
            catch (Exception e)
            {
                res = new Dictionary<string, object> { { "ok", false }, { "error", e.GetType().Name + ": " + e.Message } };
            }
            return Json.Write(res);
        }
    }

    /// <summary>Error that is meant for the user / AI (bad argument, nothing found...), not a crash.</summary>
    class UserError : Exception { public UserError(string m) : base(m) { } }
}
