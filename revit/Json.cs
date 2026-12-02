// Minimal JSON reader/writer, so the add-in needs no extra library (works on .NET Framework 4.8, 8 and 10).
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace SteveRevit
{
    static class Json
    {
        public static object Parse(string s)
        {
            var p = new Reader { S = s };
            p.Ws();
            object v = p.Val();
            p.Ws();
            if (p.I != s.Length) throw new FormatException("JSON thừa ký tự ở vị trí " + p.I);
            return v;
        }

        class Reader
        {
            public string S; public int I;
            public void Ws() { while (I < S.Length && char.IsWhiteSpace(S[I])) I++; }
            char Peek() { if (I >= S.Length) throw new FormatException("JSON bị cụt"); return S[I]; }
            public object Val()
            {
                Ws();
                char c = Peek();
                if (c == '{') return Obj();
                if (c == '[') return Arr();
                if (c == '"') return Str();
                if (c == 't') { Expect("true"); return true; }
                if (c == 'f') { Expect("false"); return false; }
                if (c == 'n') { Expect("null"); return null; }
                return Num();
            }
            void Expect(string w)
            {
                if (string.CompareOrdinal(S, I, w, 0, w.Length) != 0) throw new FormatException("JSON sai tại " + I);
                I += w.Length;
            }
            object Num()
            {
                int st = I;
                while (I < S.Length && "+-0123456789.eE".IndexOf(S[I]) >= 0) I++;
                double d;
                if (!double.TryParse(S.Substring(st, I - st), NumberStyles.Float, CultureInfo.InvariantCulture, out d))
                    throw new FormatException("Số sai tại " + st);
                return d;
            }
            string Str()
            {
                I++;
                var sb = new StringBuilder();
                while (true)
                {
                    char c = Peek(); I++;
                    if (c == '"') break;
                    if (c != '\\') { sb.Append(c); continue; }
                    char e = Peek(); I++;
                    switch (e)
                    {
                        case 'n': sb.Append('\n'); break;
                        case 'r': sb.Append('\r'); break;
                        case 't': sb.Append('\t'); break;
                        case 'b': sb.Append('\b'); break;
                        case 'f': sb.Append('\f'); break;
                        case 'u': sb.Append((char)Convert.ToInt32(S.Substring(I, 4), 16)); I += 4; break;
                        default: sb.Append(e); break;
                    }
                }
                return sb.ToString();
            }
            Dictionary<string, object> Obj()
            {
                var d = new Dictionary<string, object>();
                I++; Ws();
                if (Peek() == '}') { I++; return d; }
                while (true)
                {
                    Ws();
                    string k = Str(); Ws();
                    if (Peek() != ':') throw new FormatException("Thiếu ':' tại " + I);
                    I++;
                    d[k] = Val(); Ws();
                    char c = Peek(); I++;
                    if (c == '}') break;
                    if (c != ',') throw new FormatException("Thiếu ',' tại " + I);
                }
                return d;
            }
            List<object> Arr()
            {
                var l = new List<object>();
                I++; Ws();
                if (Peek() == ']') { I++; return l; }
                while (true)
                {
                    l.Add(Val()); Ws();
                    char c = Peek(); I++;
                    if (c == ']') break;
                    if (c != ',') throw new FormatException("Thiếu ',' tại " + I);
                }
                return l;
            }
        }

        public static string Write(object o)
        {
            var sb = new StringBuilder();
            W(sb, o);
            return sb.ToString();
        }

        static void W(StringBuilder sb, object o)
        {
            if (o == null) { sb.Append("null"); return; }
            if (o is string) { Q(sb, (string)o); return; }
            if (o is bool) { sb.Append((bool)o ? "true" : "false"); return; }
            if (o is double || o is float)
            {
                double d = Convert.ToDouble(o);
                if (double.IsNaN(d) || double.IsInfinity(d)) { sb.Append("null"); return; }
                if (d == Math.Floor(d) && Math.Abs(d) < 1e15) sb.Append(((long)d).ToString(CultureInfo.InvariantCulture));
                else sb.Append(d.ToString("R", CultureInfo.InvariantCulture));
                return;
            }
            if (o is int || o is long || o is short || o is byte || o is uint || o is ulong)
            {
                sb.Append(Convert.ToString(o, CultureInfo.InvariantCulture)); return;
            }
            var dict = o as IDictionary<string, object>;
            if (dict != null)
            {
                sb.Append('{');
                bool first = true;
                foreach (var kv in dict)
                {
                    if (!first) sb.Append(',');
                    first = false;
                    Q(sb, kv.Key); sb.Append(':'); W(sb, kv.Value);
                }
                sb.Append('}');
                return;
            }
            var en = o as IEnumerable;
            if (en != null)
            {
                sb.Append('[');
                bool first = true;
                foreach (object x in en)
                {
                    if (!first) sb.Append(',');
                    first = false;
                    W(sb, x);
                }
                sb.Append(']');
                return;
            }
            Q(sb, o.ToString());
        }

        static void Q(StringBuilder sb, string s)
        {
            sb.Append('"');
            foreach (char c in s)
            {
                switch (c)
                {
                    case '"': sb.Append("\\\""); break;
                    case '\\': sb.Append("\\\\"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\t': sb.Append("\\t"); break;
                    default:
                        if (c < 0x20) sb.Append("\\u").Append(((int)c).ToString("x4"));
                        else sb.Append(c);
                        break;
                }
            }
            sb.Append('"');
        }
    }
}
