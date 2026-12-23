;; ========================================================
;; Steve AI - lenh mo tro ly AI tu ZWCAD / AutoCAD.
;; File nay do Steve AI Connect tao va tu nap (Startup Suite).
;; Ho tro: Steve Tran | 0987 779 228
;;
;;   AI               lenh tat: mo ngay tro ly AI mac dinh
;;   STEVEAI          mo cua so AI (CL = Claude, CO = Codex, AN = Antigravity, Enter = mac dinh)
;;   STEVEAI-OPEN     mo ngay tro ly mac dinh
;;   STEVEAI-CLAUDE / STEVEAI-CODEX / STEVEAI-ANTIGRAVITY
;;   STEVEAI-SKILL    chon mot skill roi mo AI chay skill do
;;   AI-<SKILL>       chay ngay mot skill, vi du AI-CONG-3D
;;   CHUYENNTD        chuyen file trac ngang .tkd / .tdtn sang NTD cho ADSCivil (khong can AI)
;;   TKBLOCK          thong ke block / doi tuong (da chon hoac tat ca block) -> bang CAD + Excel (khong can AI)
;;   STEVECAD         mo Steve AI Connect (ket noi, danh sach tool)
;;   STEVEAI-SHARE / STEVEAI-FEATURE / STEVEAI-DIAG / STEVEAI-UPDATE / STEVEAI-OPTIONS   mo thang muc do trong Steve AI Connect
;;   Tab ribbon "Steve AI" (file SteveAI.cuix) duoc nap tu dong.
;; ========================================================
(setq *steveai-launcher* "@LAUNCHER@")
(setq *steveai-connect* "@CONNECT@")
(setq *steveai-cuix* "@CUIX@")
(setq *steveai-bin* "@BIN@")
(setq *steveai-skills* '(@SKILLS@))
(setq *steveai-trust* "@TRUST@")   ; Steve AI's own folders, ";" between them; "" = turned off in the options

;; AutoCAD: keep Steve AI's folders in Trusted Locations (TRUSTEDPATHS) of the profile in use, so AutoCAD never asks
;; "Load / Do not load" (a click on "Do not load" left the AI command missing). Only adds what is missing; AutoCAD
;; saves the list itself on exit. ZWCAD has no such check.
(defun steveai-split (s / i r)
  (while (setq i (vl-string-search ";" s)) (setq r (cons (substr s 1 i) r) s (substr s (+ i 2))))
  (reverse (cons s r)))
(defun steveai-trust ( / have add)
  (if (and (/= *steveai-trust* "") (not (wcmatch (strcase (getvar "PROGRAM")) "*ZWCAD*")))
    (progn
      (setq have (mapcar '(lambda (d) (strcase (vl-string-right-trim "\\" (vl-string-trim " " d)))) (steveai-split (getvar "TRUSTEDPATHS"))))
      (foreach d (steveai-split *steveai-trust*) (if (not (member (strcase d) have)) (setq add (cons d add))))
      (if add
        (setvar "TRUSTEDPATHS" (vl-string-trim ";" (strcat (getvar "TRUSTEDPATHS") ";" (apply 'strcat (mapcar '(lambda (d) (strcat d ";")) (reverse add))))))))))
(vl-catch-all-apply 'steveai-trust nil)

(defun steveai-ps (file extra)
  (startapp "powershell.exe"
    (strcat "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File \"" file "\"" extra))
)

;; Panel inside the CAD: the plugin is loaded once per session, nobody has to type NETLOAD.
;; Returns T when the panel is shown; nil = open the separate window instead.
;; ZWCAD | AutoCAD / Civil 3D 2021-2024 | 2026 and newer. Other versions: nil = separate window.
(defun steveai-dll ( / v f)
  (setq v (atof (getvar "ACADVER")))
  (setq f (cond ((wcmatch (strcase (getvar "PROGRAM")) "*ZWCAD*") "SteveAIPanel.ZWCAD.dll")
                ((and (>= v 24.0) (< v 25.0)) "SteveAIPanel.ACAD48.dll")
                ((>= v 25.1) "SteveAIPanel.ACADNET.dll")))
  (if f (findfile (strcat *steveai-bin* f)))
)

(defun steveai-net (dll / fd *error*)
  ;; Esc or an error while loading must not leave FILEDIA at 0 (no open / save dialogs)
  (defun *error* (m) (if fd (setvar "FILEDIA" fd)) (princ))
  (vl-load-com)
  (if (and (not steveai-show) (not (vl-bb-ref '*steveai-net*)))
    (progn
      (setq fd (getvar "FILEDIA"))
      (setvar "FILEDIA" 0)
      (vl-catch-all-apply 'vl-cmdf (list "_.NETLOAD" dll))
      (setvar "FILEDIA" fd)
      (setq fd nil)
      (vl-bb-set '*steveai-net* T)
    )
  )
)

(defun steveai-panel (client skill / dll r)
  (if (setq dll (steveai-dll))
    (progn
      (steveai-net dll)
      (setq r (vl-catch-all-apply 'steveai-show (list (if client client "") (if skill skill ""))))
      (and r (not (vl-catch-all-error-p r)))
    )
  )
)

(defun steveai-run (client skill / args)
  (if (not (steveai-panel client skill)) (steveai-window client skill))
  (princ)
)
(defun steveai-window (client skill / args)
  (if (not (findfile *steveai-launcher*))
    (princ "\nSteve AI: khong thay bo mo AI. Mo Steve AI Connect va bam Ket noi lai.")
    (progn
      (setq args "")
      (if client (setq args (strcat args " -Client " client)))
      (if skill (setq args (strcat args " -Skill " skill)))
      (steveai-ps *steveai-launcher* args)
      (princ (strcat "\nSteve AI: dang mo cua so AI" (if skill (strcat " - skill " skill) "") "..."))
    )
  )
  (princ)
)

(defun c:STEVEAI ( / k)
  (initget "CLaude COdex ANtigravity")
  (setq k (getkword "\nSteve AI - chon tro ly [CLaude/COdex/ANtigravity] <Enter = mac dinh>: "))
  (steveai-run (cond ((= k "CLaude") "claudecode") ((= k "COdex") "codex") ((= k "ANtigravity") "antigravity")) nil)
)
;; AI: lenh tat, mo ngay tro ly mac dinh (go AI + Enter)
(defun c:AI () (steveai-run nil nil))
(defun c:STEVEAI-OPEN () (steveai-run nil nil))
(defun c:STEVEAI-CLAUDE () (steveai-run "claudecode" nil))
(defun c:STEVEAI-CODEX () (steveai-run "codex" nil))
(defun c:STEVEAI-ANTIGRAVITY () (steveai-run "antigravity" nil))
(defun c:STEVEAI-GEMINI () (steveai-run "antigravity" nil))   ; old name: Gemini now runs through Antigravity

(defun c:STEVEAI-SKILL ( / i s k)
  (if (null *steveai-skills*)
    (princ "\nSteve AI: chua co skill nao.")
    (progn
      (setq i 0)
      (princ "\nCac skill co san:")
      (foreach s *steveai-skills*
        (setq i (1+ i))
        (princ (strcat "\n  " (itoa i) ". " (car s) " - " (cadr s)))
      )
      (initget 6)
      (setq k (getint (strcat "\nChon skill [1-" (itoa i) "]: ")))
      (if (and k (<= k i))
        (steveai-run nil (car (nth (1- k) *steveai-skills*)))
      )
    )
  )
  (princ)
)

;; part: home | share | feature | diag (report a problem) | help | update | options. A window that is already open is reused.
(defun steveai-open-part (part)
  (if (findfile *steveai-connect*)
    (progn (steveai-ps *steveai-connect* (strcat " -Open " part)) (princ "\nSteve AI: dang mo Steve AI Connect..."))
    (princ "\nSteve AI: khong thay Steve AI Connect. Cai lai tu GitHub steve-trantn/Steve-AI-Connect.")
  )
  (princ)
)
;; help | diag | feature | share | update | setup inside the CAD panel. No panel here, or an older plug-in is loaded: the window
;; ("setup" is the page "home" there).
(defun steveai-open-in (part / dll r)
  (if (setq dll (steveai-dll))
    (progn
      (steveai-net dll)
      (setq r (vl-catch-all-apply 'steveai-ui (list part)))
      (if (vl-catch-all-error-p r) (setq r nil))
    )
  )
  (if (not r) (steveai-open-part (if (= part "setup") "home" part)))
  (princ)
)
(defun c:STEVECAD () (steveai-open-in "setup"))
(defun c:STEVEAI-SHARE () (steveai-open-in "share"))
(defun c:STEVEAI-FEATURE () (steveai-open-in "feature"))
(defun c:STEVEAI-DIAG () (steveai-open-in "diag"))
(defun c:STEVEAI-UPDATE () (steveai-open-in "update"))
(defun c:STEVEAI-OPTIONS () (steveai-open-part "options"))

(defun c:STEVEAI-HELP () (steveai-open-in "help"))
(defun c:STEVEAI-ADSCIVIL () (steveai-open-in "adscivil"))

;;@SKILLCMDS@

;; Ribbon tab "Steve AI": load the partial menu once (the CAD remembers it afterwards)
(defun steveai-menu ( / mgs found r)
  ;; AutoCAD / Civil 3D: the plug-in bundle builds the ribbon tab (a CUIX loaded by script stays invisible there)
  (if (and (wcmatch (strcase (getvar "PROGRAM")) "*ZWCAD*") (/= *steveai-cuix* "") (findfile *steveai-cuix*))
    (progn
      (vl-load-com)
      (setq mgs (vla-get-MenuGroups (vlax-get-acad-object)))
      (vlax-for g mgs (if (= (strcase (vla-get-Name g)) "STEVEAI") (setq found T)))
      (if (not found)
        (progn
          (setq r (vl-catch-all-apply 'vla-Load (list mgs *steveai-cuix*)))
          (if (vl-catch-all-error-p r)
            (princ (strcat "\nSteve AI: chua nap duoc tab ribbon (" (vl-catch-all-error-message r) "). Go CUILOAD va chon " *steveai-cuix*))
            (princ "\nSteve AI: da them tab ribbon Steve AI.")
          )
        )
      )
    )
  )
)
;; Loaded by SteveAI.mnl, the menu is being loaded right now: loading it again from here crashed ZWCAD
;; (heap corruption on start). So only load the menu when this file was loaded some other way.
(if *steveai-from-menu*
  (setq *steveai-from-menu* nil)
  (vl-catch-all-apply 'steveai-menu nil)
)

;; New version of Steve AI Connect: once per CAD session, a hidden check that shows a small notice when there is one
;; (app\SteveAINotify.ps1 asks GitHub at most every 30 minutes and shows one notice at a time).
(defun steveai-update-notice ( / f)
  (if (and (not (and vl-bb-ref (vl-bb-ref '*steveai-notice*)))
           (/= *steveai-connect* "")
           (setq f (findfile (strcat (vl-filename-directory *steveai-connect*) "/SteveAINotify.ps1"))))
    (progn
      (if vl-bb-set (vl-bb-set '*steveai-notice* T))
      (steveai-ps f (if (wcmatch (strcase (getvar "PROGRAM")) "*ZWCAD*") " -Cad zwcad" " -Cad autocad"))
    )
  )
)
(vl-catch-all-apply 'steveai-update-notice nil)

;; ========================================================
;; TKBLOCK: thong ke block / doi tuong da chon -> bang trong CAD va / hoac file Excel. Khong can AI.
;; Chu tieng Viet trong bang viet bang ma \U+XXXX (file nay la ASCII).
;; ========================================================
(setq *steveai-pyw* "@PYW@")
(setq *steveai-tkxlsx* "@TKXLSX@")
(setq *steveai-ntdconv* "@NTDCONV@")
(setq *steveai-fontfix* "@FONTFIX@")

;; kind "B" = block (ten that cua dynamic block), "D" = doi tuong khac (theo loai)
(defun steveai-tk-key (e / d o n)
  (setq d (entget e))
  (if (= (cdr (assoc 0 d)) "INSERT")
    (progn
      (setq o (vlax-ename->vla-object e))
      (setq n (vl-catch-all-apply 'vla-get-EffectiveName (list o)))
      (if (or (vl-catch-all-error-p n) (/= (type n) 'STR) (= n "")) (setq n (cdr (assoc 2 d))))
      (list "B" n))
    (list "D" (cdr (assoc 0 d)))))

;; ((kind name count) ...): block truoc, theo ten; roi doi tuong khac
(defun steveai-tk-count (ss / i k r)
  (setq i 0 r nil)
  (repeat (sslength ss)
    (setq k (steveai-tk-key (ssname ss i)) i (1+ i))
    (if (assoc k r)
      (setq r (subst (cons k (1+ (cdr (assoc k r)))) (assoc k r) r))
      (setq r (cons (cons k 1) r))))
  (mapcar '(lambda (x) (list (car (car x)) (cadr (car x)) (cdr x)))
    (vl-sort r '(lambda (a b) (if (= (car (car a)) (car (car b)))
                                (< (strcase (cadr (car a))) (strcase (cadr (car b))))
                                (= (car (car a)) "B"))))))

(defun steveai-tk-space (doc)
  (if (and (= (getvar "TILEMODE") 0) (= (getvar "CVPORT") 1)) (vla-get-PaperSpace doc) (vla-get-ModelSpace doc)))

;; bang AcadTable: tieu de, hang dau cot, moi loai mot hang (kem hinh block neu CAD cho phep), hang tong
(defun steveai-tk-style (doc / st)
  (setq st (vla-add (vla-get-TextStyles doc) "SteveAI_Arial"))
  (vla-SetFont st "Arial" :vlax-false :vlax-false 0 34)
  st)

(defun steveai-tk-table (rows pt h / doc tb n r pic tot blk ok)
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)) n (length rows))
  (setq tb (vla-AddTable (steveai-tk-space doc) (vlax-3d-point pt) (+ n 3) 4 (* h 2.4) (* h 10)))
  (vl-catch-all-apply 'vla-put-RegenerateTableSuppressed (list tb :vlax-true))
;; Arial (TrueType): Vietnamese marks render cleanly; narrow cell margins so short headers do not wrap
  (if (not (vl-catch-all-error-p (vl-catch-all-apply 'steveai-tk-style (list doc))))
    (vl-catch-all-apply 'vla-SetTextStyle (list tb 7 "SteveAI_Arial")))
  (vl-catch-all-apply 'vla-put-HorzCellMargin (list tb (* h 0.35)))
  (vl-catch-all-apply 'vla-put-VertCellMargin (list tb (* h 0.35)))
  (foreach rt '(1 4) (vl-catch-all-apply 'vla-SetTextHeight (list tb rt h)))
  (vl-catch-all-apply 'vla-SetTextHeight (list tb 2 (* h 1.3)))
  (vl-catch-all-apply 'vla-MergeCells (list tb 0 0 0 3))
  (vla-SetText tb 0 0 "TH\U+1ED0NG K\U+00CA BLOCK / \U+0110\U+1ED0I T\U+01AF\U+1EE2NG")
  (vla-SetText tb 1 0 "STT")
  (vla-SetText tb 1 1 "H\U+00ECnh")
  (vla-SetText tb 1 2 "T\U+00EAn block / \U+0111\U+1ED1i t\U+01B0\U+1EE3ng")
  (vla-SetText tb 1 3 "S\U+1ED1 l\U+01B0\U+1EE3ng")
  (setq r 2 tot 0 pic nil)
  (foreach x rows
    (vla-SetText tb r 0 (itoa (1- r)))
    (vla-SetText tb r 2 (if (= (car x) "B") (cadr x) (strcat (cadr x) " (\U+0111\U+1ED1i t\U+01B0\U+1EE3ng)")))
    (vla-SetText tb r 3 (itoa (caddr x)))
    (setq tot (+ tot (caddr x)))
    (if (= (car x) "B")
      (progn
        (setq blk (vl-catch-all-apply 'vla-item (list (vla-get-Blocks doc) (cadr x))))
        (if (not (vl-catch-all-error-p blk))
          (progn
            (setq ok (vl-catch-all-apply 'vla-SetBlockTableRecordId (list tb r 1 (vla-get-ObjectID blk) :vlax-true)))
            (if (vl-catch-all-error-p ok)
              (setq ok (vl-catch-all-apply '(lambda () (vla-SetBlockTableRecordId32 tb r 1 (vla-get-ObjectID32 blk) :vlax-true)))))
            (if (not (vl-catch-all-error-p ok)) (setq pic T))))))
    (setq r (1+ r)))
  (vla-SetText tb r 2 "T\U+1ED4NG C\U+1ED8NG")
  (vla-SetText tb r 3 (itoa tot))
  (vl-catch-all-apply 'vla-SetColumnWidth (list tb 0 (* h 4.5)))
  (vl-catch-all-apply 'vla-SetColumnWidth (list tb 1 (* h 5)))
  (vl-catch-all-apply 'vla-SetColumnWidth (list tb 2 (* h 22)))
  (vl-catch-all-apply 'vla-SetColumnWidth (list tb 3 (* h 7)))
  (vl-catch-all-apply 'vla-SetAlignment (list tb 1 5))   ; acDataRow: acMiddleCenter
  (vl-catch-all-apply 'vla-SetAlignment (list tb 4 5))   ; acHeaderRow
  (setq r 2)
  (repeat (1+ n) (vl-catch-all-apply 'vla-SetCellAlignment (list tb r 2 4)) (setq r (1+ r)))   ; cot ten: can trai
  (setq r 0) (repeat (+ n 3) (vl-catch-all-apply 'vla-SetRowHeight (list tb r (* h (if (= r 0) 2.6 2.2)))) (setq r (1+ r)))
  (if (not pic) (vl-catch-all-apply 'vla-DeleteColumns (list tb 1 1)))   ; CAD khong ve duoc hinh block: bo cot Hinh
  (vl-catch-all-apply 'vla-put-RegenerateTableSuppressed (list tb :vlax-false))
  tb)

;; khong tao duoc AcadTable: viet danh sach bang chu
(defun steveai-tk-text (rows pt h / y)
  (setq y (cadr pt))
  (foreach s (cons "TH\U+1ED0NG K\U+00CA BLOCK / \U+0110\U+1ED0I T\U+01AF\U+1EE2NG"
                   (mapcar '(lambda (x) (strcat (cadr x) " : " (itoa (caddr x)))) rows))
    (entmake (list '(0 . "TEXT") (list 10 (car pt) y 0.0) (cons 40 h) (cons 1 s)))
    (setq y (- y (* h 1.8)))))

;; file Excel: ghi danh sach ra file tam (UTF-16), Python cua Steve AI (openpyxl) tao .xlsx roi mo len
(defun steveai-tk-excel (rows / fso tmp f out)
  (cond
    ((not (and (findfile *steveai-pyw*) (findfile *steveai-tkxlsx*)))
      (princ "\nSteve AI: chua co Python cua Steve AI. Mo Steve AI Connect, bam Ket noi lai."))
    ((setq out (getfiled "Luu file Excel thong ke"
                         (strcat (getvar "DWGPREFIX") (vl-filename-base (getvar "DWGNAME")) " - thong ke block.xlsx") "xlsx" 1))
      (setq tmp (strcat (vl-string-right-trim "\\/" (getvar "TEMPPREFIX")) "\\steveai-tkblock.txt"))
      (setq fso (vlax-create-object "Scripting.FileSystemObject"))
      (setq f (vlax-invoke fso 'CreateTextFile tmp :vlax-true :vlax-true))
      (foreach x rows (vlax-invoke f 'WriteLine (strcat (car x) "\t" (cadr x) "\t" (itoa (caddr x)))))
      (vlax-invoke f 'Close)
      (vlax-release-object fso)
      (startapp *steveai-pyw* (strcat "\"" *steveai-tkxlsx* "\" \"" tmp "\" \"" out "\" \"" (getvar "DWGNAME") "\""))
      (princ (strcat "\nSteve AI: dang ghi file Excel, file tu mo khi xong: " out)))
    (T (princ "\nSteve AI: khong xuat Excel."))))

(defun c:TKBLOCK ( / *error* ss rows k pt h doc tb hd)
  (vl-load-com)
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))
  (defun *error* (m) (vl-catch-all-apply 'vla-EndUndoMark (list doc)) (if (not (wcmatch (strcase m) "*CANCEL*,*QUIT*,*BREAK*")) (princ (strcat "\nLoi: " m))) (princ))
  ;; objects picked before the command: count those. Otherwise: every block of the drawing, or pick (Enter)
  (if (not (setq ss (cadr (ssgetfirst))))
    (progn
      (initget "Tatca Chon")
      (if (= (getkword "\nThong ke [Tat ca block trong ban ve/Chon doi tuong] <Chon doi tuong>: ") "Tatca")
        (if (not (setq ss (ssget "_X" '((0 . "INSERT"))))) (princ "\nBan ve khong co block nao."))
        (progn
          (princ "\nChon cac block / doi tuong can thong ke (chon 1 hoac nhieu, Enter de xong):")
          (setq ss (ssget))))))
  (if (not ss)
    (princ "\nChua chon doi tuong nao.")
    (progn
      (setq rows (steveai-tk-count ss))
      (princ (strcat "\nDa thong ke " (itoa (sslength ss)) " doi tuong, " (itoa (length rows)) " loai:"))
      (foreach x rows (princ (strcat "\n  " (cadr x) " : " (itoa (caddr x)))))
      (initget "Bang Excel Ca")
      (setq k (getkword "\nXuat ra [Bang CAD/Excel/Ca hai] <Ca hai>: "))
      (if (not k) (setq k "Ca"))
      (if (member k '("Bang" "Ca"))
        (if (setq pt (getpoint "\nChon diem dat bang (goc tren ben trai): "))
          (progn
            (setq hd (/ (getvar "VIEWSIZE") 60.0))
            (initget 6)
            (setq h (getdist pt (strcat "\nChieu cao chu <" (rtos hd 2 2) ">: ")))
            (if (not h) (setq h hd))
            (vla-StartUndoMark doc)
            (setq tb (vl-catch-all-apply 'steveai-tk-table (list rows (trans pt 1 0) h)))
            (if (vl-catch-all-error-p tb) (steveai-tk-text rows (trans pt 1 0) h))
            (vla-EndUndoMark doc)
            (princ "\nDa ve bang thong ke (go U de hoan tac)."))))
      (if (member k '("Excel" "Ca")) (steveai-tk-excel rows))))
  (princ))
(defun c:STEVEAI-TKBLOCK () (c:TKBLOCK))

;; CHUYENNTD: file trac ngang .tkd / .tdtn -> NTD cho ADSCivil. Python cua Steve AI lam, khong can AI.
(defun c:CHUYENNTD ( / f)
  (cond
    ((not (and (findfile *steveai-pyw*) (findfile *steveai-ntdconv*)))
      (princ "\nSteve AI: chua co Python cua Steve AI. Mo Steve AI Connect, bam Ket noi lai."))
    ((setq f (getfiled "Chon file trac ngang can chuyen sang NTD (.tkd hoac .tdtn)" (getvar "DWGPREFIX") "tkd;tdtn" 0))
      (startapp *steveai-pyw* (strcat "\"" *steveai-ntdconv* "\" \"" f "\""))
      (princ "\nSteve AI: dang chuyen, ket qua hien trong hop thoai.")))
  (princ))
(defun c:STEVEAI-CHUYENNTD () (c:CHUYENNTD))

;; SUAFONT: chu TCVN3 (.VnTime) / VNI trong ca ban ve -> Unicode. Python cua Steve AI quet, cho xem truoc roi moi doi. Khong can AI.
(defun c:SUAFONT ()
  (vl-load-com)
  (cond
    ((not (and (findfile *steveai-pyw*) (findfile *steveai-fontfix*)))
      (princ "\nSteve AI: chua co Python cua Steve AI. Mo Steve AI Connect, bam Ket noi lai."))
    (T
      (startapp *steveai-pyw* (strcat "\"" *steveai-fontfix* "\" " (if (wcmatch (strcase (getvar "PROGRAM")) "*ZWCAD*") "zwcad" "autocad")
                                      " " (itoa (vla-get-HWND (vlax-get-acad-object)))))
      (princ "\nSteve AI: dang tim chu font cu trong ban ve, cho hop thoai hien len (ban ve lon co the mat vai chuc giay)...")))
  (princ))
(defun c:STEVEAI-SUAFONT () (c:SUAFONT))

(princ "\nSteve AI: go AI (hoac bam tab ribbon Steve AI) de mo tro ly AI.")
(princ)
