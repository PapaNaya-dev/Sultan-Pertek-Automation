;; PERTEK AUTOMATION v6.4 - DXF NATIVE + ESCAPE-AWARE
;; Fixed: Handles \{\{ \}\} braces in MText DXF storage
(vl-load-com)

(setq *pertek-ver* "6.4")
(setq *pertek-root* "D:/project_eric/CAD")
(setq *pertek-loader-js* (strcat *pertek-root* "/ui/loader.js"))

;;; ===== DASHBOARD =====
(defun c:pertekui ()
  (setvar "SECUREREMOTEACCESS" 0)
  (setvar "TRUSTEDDOMAINS" (strcat (getvar "TRUSTEDDOMAINS") ";" *pertek-root* "/*"))
  (command "._webload" "L" *pertek-loader-js*)
  (princ (strcat "\n[PERTEK AUTOMATION v" *pertek-ver* "] Dashboard loaded."))
  (princ)
)

;;; ===== VERSION CHECK =====
(defun c:pertekver ()
  (princ (strcat "\n>>> PERTEK AUTOMATION v" *pertek-ver* " aktif <<<"))
  (princ)
)

;;; ===== BUILD DXF SEARCH PATTERN =====
;;; Converts "{{TAG}}" to "\{\{TAG\}\}" which is how MText stores it
(defun build-dxf-pattern (tag / inner len)
  (setq len (strlen tag))
  (if (and (>= len 5)
           (= (substr tag 1 2) "{{")
           (= (substr tag (- len 1) 2) "}}"))
    (progn
      (setq inner (substr tag 3 (- len 4)))
      (strcat "\\{\\{" inner "\\}\\}")
    )
    tag
  )
)

;;; ===== CASE-INSENSITIVE STRING REPLACE =====
(defun ci-str-replace (text find repl / utext ufind pos flen before after)
  (setq ufind (strcase find))
  (setq flen (strlen find))
  (setq utext (strcase text))
  (while (setq pos (vl-string-search ufind utext))
    (if (> pos 0)
      (setq before (substr text 1 pos))
      (setq before "")
    )
    (if (< (+ pos flen) (strlen text))
      (setq after (substr text (+ pos flen 1)))
      (setq after "")
    )
    (setq text (strcat before repl after))
    (setq utext (strcase text))
  )
  text
)

;;; ===== REPLACE TAG IN ONE ENTITY VIA ENTMOD =====
(defun tag-replace-ent (ename tag repl / edata text pair dxf-pat dxf-up tag-up found new-text new-pair)
  (setq found 0)
  (setq edata (entget ename))
  (if (null edata) (setq found 0)
    (progn
      (setq tag-up (strcase tag))
      (setq dxf-pat (build-dxf-pattern tag))
      (setq dxf-up (strcase dxf-pat))

      (foreach pair edata
        (if (or (= (car pair) 1) (= (car pair) 3))
          (progn
            (setq text (cdr pair))
            ;; Try escaped braces first (most common for MText)
            (if (vl-string-search dxf-up (strcase text))
              (progn
                (setq new-text (ci-str-replace text dxf-pat repl))
                (setq new-pair (cons (car pair) new-text))
                (setq edata (subst new-pair pair edata))
                (setq found (1+ found))
              )
              ;; Try literal braces (for plain TEXT entities)
              (if (vl-string-search tag-up (strcase text))
                (progn
                  (setq new-text (ci-str-replace text tag repl))
                  (setq new-pair (cons (car pair) new-text))
                  (setq edata (subst new-pair pair edata))
                  (setq found (1+ found))
                )
              )
            )
          )
        )
      )

      (if (> found 0)
        (progn (entmod edata) (entupd ename))
      )
    )
  )
  (if (> found 0) 1 0)
)

;;; ===== SCAN ENTIRE DRAWING =====
(defun scan-and-replace (tag repl / ss i ename count blk-rec blk-ent ae ad)
  (setq count 0)

  ;; TEXT entities
  (setq ss (ssget "_X" '((0 . "TEXT"))))
  (if ss
    (repeat (setq i (sslength ss))
      (setq count (+ count (tag-replace-ent (ssname ss (setq i (1- i))) tag repl)))
    )
  )

  ;; MTEXT entities
  (setq ss (ssget "_X" '((0 . "MTEXT"))))
  (if ss
    (repeat (setq i (sslength ss))
      (setq count (+ count (tag-replace-ent (ssname ss (setq i (1- i))) tag repl)))
    )
  )

  ;; Attributes on block inserts
  (setq ss (ssget "_X" '((0 . "INSERT") (66 . 1))))
  (if ss
    (repeat (setq i (sslength ss))
      (setq ename (ssname ss (setq i (1- i))))
      (setq ae (entnext ename))
      (while ae
        (setq ad (entget ae))
        (if (and ad (= (cdr (assoc 0 ad)) "ATTRIB"))
          (progn
            (setq count (+ count (tag-replace-ent ae tag repl)))
            (setq ae (entnext ae))
          )
          (setq ae nil)
        )
      )
    )
  )

  ;; Block definitions
  (setq blk-rec (tblnext "BLOCK" T))
  (while blk-rec
    (if (not (wcmatch (cdr (assoc 2 blk-rec)) "*|*"))
      (progn
        (setq blk-ent (cdr (assoc -2 blk-rec)))
        (while blk-ent
          (if (member (cdr (assoc 0 (entget blk-ent))) '("TEXT" "MTEXT"))
            (setq count (+ count (tag-replace-ent blk-ent tag repl)))
          )
          (setq blk-ent (entnext blk-ent))
        )
      )
    )
    (setq blk-rec (tblnext "BLOCK"))
  )

  count
)

;;; ===== BRIDGE FUNCTION FOR DASHBOARD =====
(defun replace-text-tags (tag val / cnt)
  (setq cnt (scan-and-replace tag val))
  (princ (strcat "\n   => " tag " : " (itoa cnt) " TERGANTI"))
  (princ)
)

;;; ===== QUICK TEST =====
(defun c:testtag (/ ss i en ed tx pat)
  (princ (strcat "\n=== TES TAG v" *pertek-ver* " ==="))
  (setq ss (ssget "_X" '((0 . "MTEXT"))))
  (if ss
    (progn
      (princ (strcat "\nDitemukan " (itoa (sslength ss)) " MTEXT"))
      (repeat (setq i (sslength ss))
        (setq en (ssname ss (setq i (1- i))))
        (setq tx (cdr (assoc 1 (entget en))))
        (setq pat (build-dxf-pattern "{{NO_PERTEK}}"))
        (princ (strcat "\n  DXF=[" (if (> (strlen tx) 60) (strcat (substr tx 1 60) "...") tx) "]"))
        (princ (strcat "\n  PAT=[" pat "]"))
        (if (vl-string-search (strcase pat) (strcase tx))
          (princ "\n  >>> COCOK! Tag akan terganti <<<")
          (if (vl-string-search "NO_PERTEK" (strcase tx))
            (princ "\n  >>> Kata ditemukan tapi pola tidak cocok <<<")
            (princ "\n  --- Tidak mengandung NO_PERTEK ---")
          )
        )
      )
    )
    (princ "\nTidak ada MTEXT ditemukan.")
  )
  (princ "\n=== SELESAI ===")
  (princ)
)

;;; ===== DIAGNOSTIK =====
(defun c:checktags (/ ss i en tx n)
  (princ (strcat "\n=== CHECKTAGS v" *pertek-ver* " ==="))
  (setq n 0)
  (setq ss (ssget "_X" '((0 . "TEXT,MTEXT"))))
  (if ss
    (repeat (setq i (sslength ss))
      (setq en (ssname ss (setq i (1- i))))
      (setq tx (cdr (assoc 1 (entget en))))
      (if (and tx (or (vl-string-search "PERTEK" (strcase tx))
                      (vl-string-search "KOTAK" (strcase tx))
                      (vl-string-search "X_1" (strcase tx))
                      (vl-string-search "ZONA" (strcase tx))))
        (progn
          (setq n (1+ n))
          (princ (strcat "\n [" (cdr (assoc 0 (entget en))) "] " tx))
        )
      )
    )
  )
  (princ (strcat "\nTotal: " (itoa n) " tag"))
  (princ)
)

;;; ===== PICKCOORDS =====
(defun c:pickcoords (/ pt1 pt2 pt3 pt4 pts i)
  (princ "\n=== PICK KOORDINAT (v6.1) ===")
  (setq pt1 (getpoint "\nTitik 1 (Kiri Bawah): "))
  (if pt1
    (progn
      (setq pt2 (getpoint pt1 "\nTitik 2 (Kanan Bawah): "))
      (setq pt3 (getpoint pt2 "\nTitik 3 (Kanan Atas): "))
      (setq pt4 (getpoint pt3 "\nTitik 4 (Kiri Atas): "))
      (setq pts (list pt1 pt2 pt3 pt4))
      (command "_.UNDO" "BEGIN")
      (setq i 1)
      (foreach pt pts
        (replace-text-tags (strcat "{{X_" (itoa i) "}}") (rtos (car pt) 2 3))
        (replace-text-tags (strcat "{{Y_" (itoa i) "}}") (rtos (cadr pt) 2 3))
        (replace-text-tags (strcat "{{X" (itoa i) "}}") (rtos (car pt) 2 3))
        (replace-text-tags (strcat "{{Y" (itoa i) "}}") (rtos (cadr pt) 2 3))
        (setq i (1+ i))
      )
      (command "_.UNDO" "END")
      (command "_.REGEN")
      (princ "\nKoordinat selesai diisi.")
    )
  )
  (princ)
)

;;; ===== UTIL: Extract viewport tag ID =====
;;; From "\{\{KOTAK_1\}\}" extracts "KOTAK_1"
;;; From "\{\{GBR_PJU\}\}" extracts "GBR_PJU"
(defun extract-vp-id (text / utext pos id ch c)
  (setq utext (strcase text))
  ;; Try KOTAK first, then GBR_
  (setq pos (vl-string-search "KOTAK" utext))
  (if (null pos) (setq pos (vl-string-search "GBR_" utext)))
  (if (null pos) (setq pos (vl-string-search "INSET" utext)))
  (if pos
    (progn
      (setq id "")
      (setq pos (1+ pos)) ;; substr is 1-indexed
      (setq ch (substr utext pos 1))
      (setq c (ascii ch))
      (while (and (<= pos (strlen utext))
                  (or (and (>= c 48) (<= c 57))
                      (and (>= c 65) (<= c 90))
                      (= c 95)))
        (setq id (strcat id ch))
        (setq pos (1+ pos))
        (if (<= pos (strlen utext))
          (progn (setq ch (substr utext pos 1)) (setq c (ascii ch)))
          (setq c 0)
        )
      )
      id
    )
    nil
  )
)

;;; ===== SYNCVP: Find nearest viewport =====
(defun syncvp-nearest-vp (pt layout / ss i en ed obj pm px bl tr cp d dmin best)
  (setq best nil dmin 1e12)
  (setq ss (ssget "_X" (list '(0 . "VIEWPORT") (cons 410 layout))))
  (if ss
    (repeat (setq i (sslength ss))
      (setq en (ssname ss (setq i (1- i))))
      (setq ed (entget en))
      (if (> (cdr (assoc 69 ed)) 1)
        (progn
          (setq obj (vlax-ename->vla-object en))
          (if (not (vl-catch-all-error-p (vl-catch-all-apply 'vla-GetBoundingBox (list obj 'pm 'px))))
            (progn
              (setq bl (vlax-safearray->list pm))
              (setq tr (vlax-safearray->list px))
              (setq cp (list (/ (+ (car bl) (car tr)) 2.0) (/ (+ (cadr bl) (cadr tr)) 2.0)))
              (setq d (distance pt cp))
              (if (< d dmin) (progn (setq dmin d) (setq best en)))
            )
          )
        )
      )
    )
  )
  best
)

;;; ===== SYNCVP: Find nearest polyline in Model Space (Fast Layer Filter) =====
(defun syncvp-nearest-poly (pt / ss i en obj pm px bl tr cp d best-inside dmin-inside best-outside dmin-outside)
  ;; HANYA mencari polyline yang ada di layer FRAME_VP untuk menghindari lag parah!
  (setq ss (ssget "_X" '((0 . "LWPOLYLINE") (8 . "FRAME_VP") (410 . "Model"))))
  (setq best-inside nil dmin-inside 1e12)
  (setq best-outside nil dmin-outside 1e12)
  (if ss
    (repeat (setq i (sslength ss))
      (setq en (ssname ss (setq i (1- i))))
      (setq obj (vlax-ename->vla-object en))
      (if (not (vl-catch-all-error-p (vl-catch-all-apply 'vla-GetBoundingBox (list obj 'pm 'px))))
        (progn
          (setq bl (vlax-safearray->list pm))
          (setq tr (vlax-safearray->list px))
          (setq cp (list (/ (+ (car bl) (car tr)) 2.0) (/ (+ (cadr bl) (cadr tr)) 2.0)))
          (setq d (distance pt cp))
          ;; Filter out tiny polylines (like dimension arrows)
          (if (and (> (- (car tr) (car bl)) 5.0) (> (- (cadr tr) (cadr bl)) 5.0))
            (progn
              ;; Check if the text point is INSIDE the bounding box
              (if (and (>= (car pt) (car bl)) (<= (car pt) (car tr))
                       (>= (cadr pt) (cadr bl)) (<= (cadr pt) (cadr tr)))
                ;; Inside
                (if (< d dmin-inside) (progn (setq dmin-inside d) (setq best-inside en)))
                ;; Outside
                (if (< d dmin-outside) (progn (setq dmin-outside d) (setq best-outside en)))
              )
            )
          )
        )
      )
    )
  )
  (if best-inside best-inside best-outside)
)

;;; ===== HELPER: Snap Scale to Standard Map Scales =====
(defun snap-scale (val / stds best diff cdiff)
  (setq stds '(100 150 200 250 300 400 500 600 750 800 900 1000 1250 1500 2000 2500 3000 4000 5000 7500 10000))
  (setq best (car stds) diff (abs (- val best)))
  (foreach s (cdr stds)
    (setq cdiff (abs (- val s)))
    (if (< cdiff diff)
      (progn (setq best s) (setq diff cdiff))
    )
  )
  best
)

;;; ===== SYNCVP MAIN =====
(defun c:syncvp (/ doc lname ss i en tx kid pt ve vo ssm j me mt mkid mp box pm px bl tr cp lk v-scale scale-raw scale-snapped exact-v-scale num tag-to-replace)
  (princ "\n=== SYNC VIEWPORT (v6.4) ===")
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))

  (vlax-for lay (vla-get-Layouts doc)
    (setq lname (vla-get-Name lay))
    (if (/= lname "Model")
      (progn
        (setvar "CTAB" lname)
        (command "_.pspace")
        (princ (strcat "\n\n--- Layout: " lname " ---"))

        ;; Find viewport labels (KOTAK_*, GBR_*, INSET_*) in this layout
        (setq ss (ssget "_X" (list '(0 . "TEXT,MTEXT") (cons 410 lname))))
        (if ss
          (repeat (setq i (sslength ss))
            (setq en (ssname ss (setq i (1- i))))
            (setq tx (cdr (assoc 1 (entget en))))
            (if (and tx (or (vl-string-search "KOTAK" (strcase tx))
                            (vl-string-search "GBR_" (strcase tx))
                            (vl-string-search "INSET" (strcase tx))))
              (progn
                (setq kid (extract-vp-id tx))
                (setq pt (cdr (assoc 10 (entget en))))
                (princ (strcat "\n   Label: " kid " at (" (rtos (car pt) 2 1) "," (rtos (cadr pt) 2 1) ")"))

                ;; Find NEAREST viewport (not point-in-box)
                (setq ve (syncvp-nearest-vp pt lname))
                (if ve
                  (progn
                    (princ (strcat " VP#" (itoa (cdr (assoc 69 (entget ve))))))
                    (setq vo (vlax-ename->vla-object ve))

                    ;; Find matching label in Model Space
                    (setq ssm (ssget "_X" '((0 . "TEXT,MTEXT") (410 . "Model"))))
                    (if ssm
                      (progn
                        (setq j 0)
                        (while (< j (sslength ssm))
                          (setq me (ssname ssm j))
                          (setq mt (cdr (assoc 1 (entget me))))
                          (setq mkid (if mt (extract-vp-id mt) nil))
                          (if (and kid mkid (= kid mkid))
                            (progn
                              (setq mp (cdr (assoc 10 (entget me))))
                              (princ (strcat "\n   Model: " mkid " at (" (rtos (car mp) 2 1) "," (rtos (cadr mp) 2 1) ")"))

                              ;; Find nearest polyline box
                              (setq box (syncvp-nearest-poly mp))
                              (if box
                                (progn
                                  (vla-GetBoundingBox (vlax-ename->vla-object box) 'pm 'px)
                                  (setq bl (vlax-safearray->list pm))
                                  (setq tr (vlax-safearray->list px))
                                  (setq cp (list (/ (+ (car bl) (car tr)) 2.0) (/ (+ (cadr bl) (cadr tr)) 2.0)))
                                  (princ (strcat "\n   Box center: (" (rtos (car cp) 2 1) "," (rtos (cadr cp) 2 1) ")"))

                                  ;; Unlock VP, zoom, re-lock
                                  (setq lk (= (vla-get-DisplayLocked vo) :vlax-true))
                                  (if lk (vla-put-DisplayLocked vo :vlax-false))
                                  (command "_.mspace")
                                  (setvar "CVPORT" (cdr (assoc 69 (entget ve))))
                                  (command "_.zoom" "W"
                                    (list (car bl) (cadr bl))
                                    (list (car tr) (cadr tr))
                                  )
                                  (command "_.pspace")
                                  (if lk (vla-put-DisplayLocked vo :vlax-true))
                                  (princ " -> SYNCED!")

                                  ;; AUTOMATIC SCALE REPLACEMENT (ROUNDED & EXACT)
                                  (if (vl-string-search "KOTAK_" kid)
                                    (progn
                                      (setq v-scale (vla-get-CustomScale vo))
                                      (setq scale-raw (fix (+ 0.5 (* v-scale 1000.0))))
                                      (setq scale-snapped (snap-scale scale-raw))
                                      
                                      ;; Force viewport scale to be mathematically exact
                                      (setq exact-v-scale (/ scale-snapped 1000.0))
                                      (vla-put-CustomScale vo exact-v-scale)

                                      (setq num (substr kid 7))
                                      (setq tag-to-replace (strcat "{{SKALA_PETA" num "}}"))
                                      (replace-text-tags tag-to-replace (strcat "1:" (itoa scale-snapped)))
                                      (princ (strcat " [Skala " tag-to-replace " disempurnakan ke -> 1:" (itoa scale-snapped) "]"))
                                    )
                                  )

                                  (setq j (sslength ssm))
                                )
                                (princ "\n   -> No polyline nearby!")
                              )
                            )
                          )
                          (setq j (1+ j))
                        )
                      )
                      (princ "\n   -> No text in Model Space")
                    )
                  )
                  (princ "\n   -> No viewport found!")
                )
              )
            )
          )
          (princ "\n   (no KOTAK labels)")
        )
      )
    )
  )
  (princ "\n\n=== SYNC SELESAI ===")
  (princ)
)

;;; ===== EXPLODE POLYLINES (SAFE LAYER MODE) =====
;;; Mem-bypass FRAME_VP sehingga sangat cepat (0 lag)
(defun c:xpoly (/ ss)
  (princ "\n=== EXPLODE POLYLINE (Abaikan FRAME_VP) ===")
  (setq ss (ssget "_X" '((0 . "LWPOLYLINE,POLYLINE") (-4 . "<NOT") (8 . "FRAME_VP") (-4 . "NOT>") (410 . "Model"))))
  (if ss
    (progn
      (setvar "QAFLAGS" 1)
      (command "_.EXPLODE" ss "")
      (setvar "QAFLAGS" 0)
      (princ (strcat "\nBerhasil explode " (itoa (sslength ss)) " polyline (Layer FRAME_VP aman dari explode)."))
    )
    (princ "\nTidak ada polyline di Model yang bisa di-explode.")
  )
  (princ)
)

;;; ===== AUTOGRID =====
;;; Automatically generates UTM coordinate grid with adaptive interval based on polyline bounding box
(defun make-grid-line (p1 p2 lay)
  (entmake (list '(0 . "LINE") (cons 8 lay) (cons 10 p1) (cons 11 p2)))
)

(defun make-grid-text (pt txt h rot ax ay lay)
  (entmake (list '(0 . "TEXT") (cons 8 lay) (cons 10 pt) (cons 40 h) (cons 1 txt) (cons 50 rot) (cons 72 ax) (cons 11 pt) (cons 73 ay)))
)

(defun c:autogrid (/ ss en obj pm px bl tr w h max-dim rough p intv sx ex sy ey x y txt-h offset lay-g lay-t txt)
  (princ "\n=== AUTO GRID UTM ===")
  (setq ss (ssget '((0 . "LWPOLYLINE"))))
  (if ss
    (progn
      (setq lay-g "GRID_UTM_GARIS" lay-t "GRID_UTM_TEKS")
      (command "_.-LAYER" "M" lay-g "C" "8" "" "")
      (command "_.-LAYER" "M" lay-t "C" "2" "" "")
      
      (setq en (ssname ss 0))
      (setq obj (vlax-ename->vla-object en))
      (vla-GetBoundingBox obj 'pm 'px)
      (setq bl (vlax-safearray->list pm))
      (setq tr (vlax-safearray->list px))
      
      (setq w (- (car tr) (car bl)))
      (setq h (- (cadr tr) (cadr bl)))
      (setq max-dim (max w h))
      
      ;; Adaptive properties (Approx 1.5% of max dimension for text size)
      (setq txt-h (* max-dim 0.015))
      (setq offset (* txt-h 0.8))
      
      ;; Auto Interval Math (Adjusted for wider/coarser grids)
      (setq rough (/ max-dim 3.0))
      (setq p 1.0)
      (while (>= rough 10.0) (setq rough (/ rough 10.0)) (setq p (* p 10.0)))
      (while (< rough 1.0) (setq rough (* rough 10.0)) (setq p (/ p 10.0)))
      (setq intv (cond ((<= rough 2.0) (* 1.0 p)) ((<= rough 5.0) (* 2.0 p)) (t (* 5.0 p))))
      
      (princ (strcat "\n   Area Width: " (rtos w 2 1) " | Adapt Interval: " (rtos intv 2 1)))
      
      (setq sx (* (fix (/ (car bl) intv)) intv))
      (setq sy (* (fix (/ (cadr bl) intv)) intv))
      
      (command "_.UNDO" "BEGIN")
      
      ;; Frame boundary
      (make-grid-line (list (car bl) (cadr bl)) (list (car tr) (cadr bl)) lay-g)
      (make-grid-line (list (car tr) (cadr bl)) (list (car tr) (cadr tr)) lay-g)
      (make-grid-line (list (car tr) (cadr tr)) (list (car bl) (cadr tr)) lay-g)
      (make-grid-line (list (car bl) (cadr tr)) (list (car bl) (cadr bl)) lay-g)
      
      ;; X-Axis (Easting Lines)
      (setq x sx)
      (while (<= x (car tr))
        (if (>= x (car bl))
          (progn
            (make-grid-line (list x (cadr bl)) (list x (cadr tr)) lay-g)
            (setq txt (strcat "E " (rtos x 2 2)))
            ;; TOP Text (ax=1 center, ay=1 bottom)
            (make-grid-text (list x (+ (cadr tr) offset)) txt txt-h 0.0 1 1 lay-t)
            ;; BOTTOM Text (ax=1 center, ay=3 top)
            (make-grid-text (list x (- (cadr bl) offset)) txt txt-h 0.0 1 3 lay-t)
          )
        )
        (setq x (+ x intv))
      )
      
      ;; Y-Axis (Northing Lines)
      (setq y sy)
      (while (<= y (cadr tr))
        (if (>= y (cadr bl))
          (progn
            (make-grid-line (list (car bl) y) (list (car tr) y) lay-g)
            (setq txt (strcat "N " (rtos y 2 2)))
            ;; LEFT Text (rot=PI/2 [1.5708], ax=1 center, ay=1 bottom)
            (make-grid-text (list (- (car bl) offset) y) txt txt-h 1.5707963 1 1 lay-t)
            ;; RIGHT Text (rot=-PI/2 [4.71239], ax=1 center, ay=1 bottom)
            (make-grid-text (list (+ (car tr) offset) y) txt txt-h 4.7123889 1 1 lay-t)
          )
        )
        (setq y (+ y intv))
      )
      
      (command "_.UNDO" "END")
      (princ "\n   -> Sukses membuat Grid UTM.")
    )
    (princ "\n   -> Batal. Silakan buat/pilih Polyline dulu.")
  )
  (princ)
)

;;; ===== BATCHPLOT =====
(defun c:batchplot (/ dlg)
  (setq dlg (getfiled "Output PDF" "Pertek_Semua_Layout" "pdf" 1))
  (if dlg
    (progn
      (princ "\nMemproses Export semua Layout menjadi 1 PDF...")
      (command "_.-EXPORT" "PDF" "ALL" dlg)
      (princ (strcat "\nBerhasil Plot ke: " dlg))
    )
    (princ "\nBatal Plot.")
  )
  (princ)
)

;;; ===== BROWSEQR =====
;;; Inserts QR image into ALL layouts at FRAME_QR rectangle
(defun c:browseqr (/ f doc lname ss en obj pm px bl tr fw ins-pt prev-ent new-ent img-obj ibl itr img-w sf)
  (setq f (getfiled "Pilih QR Code" "" "png;jpg;jpeg;bmp" 8))
  (if f
    (progn
      (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))
      (princ "\n=== INSERT QR CODE ===")
      (vlax-for lay (vla-get-Layouts doc)
        (setq lname (vla-get-Name lay))
        (if (/= lname "Model")
          (progn
            (setvar "CTAB" lname)
            (command "_.pspace")

            ;; Find FRAME_QR in THIS layout
            (setq ss (ssget "_X" (list
              '(0 . "LWPOLYLINE")
              '(8 . "FRAME_QR")
              (cons 410 lname)
            )))
            (if ss
              (progn
                (setq en (ssname ss 0))
                (setq obj (vlax-ename->vla-object en))
                (vla-GetBoundingBox obj 'pm 'px)
                (setq bl (vlax-safearray->list pm))
                (setq tr (vlax-safearray->list px))
                (setq fw (- (car tr) (car bl)))
                (setq ins-pt (list (car bl) (cadr bl)))

                ;; Remember last entity before insert
                (setq prev-ent (entlast))

                ;; Insert image at scale 1 using proven command
                (command "._-IMAGE" "A" f ins-pt "1" "0")

                ;; Check if new entity was created
                (setq new-ent (entlast))
                (if (/= new-ent prev-ent)
                  (progn
                    ;; Get image natural width
                    (setq img-obj (vlax-ename->vla-object new-ent))
                    (if (not (vl-catch-all-error-p
                          (vl-catch-all-apply 'vla-GetBoundingBox (list img-obj 'ibl 'itr))))
                      (progn
                        (setq img-w (- (car (vlax-safearray->list itr)) (car (vlax-safearray->list ibl))))
                        (if (> img-w 0)
                          (progn
                            (setq sf (/ fw img-w))
                            ;; Scale image to fit frame
                            (command "_.SCALE" new-ent "" ins-pt sf)
                            (princ (strcat "\n   " lname " -> QR OK (scale=" (rtos sf 2 4) ")"))
                          )
                          (princ (strcat "\n   " lname " -> QR inserted (no scale)"))
                        )
                      )
                      (princ (strcat "\n   " lname " -> QR inserted (scale 1)"))
                    )
                  )
                  (princ (strcat "\n   " lname " -> QR insert FAILED"))
                )
              )
              (princ (strcat "\n   " lname " -> no FRAME_QR"))
            )
          )
        )
      )
      (princ "\n=== QR SELESAI ===")
    )
  )
  (princ)
)

;;; ===== AUTO-INIT =====
(setq *pertek-ver* "6.4")
(c:pertekui)
(princ (strcat "\n  PERTEK AUTOMATION v" *pertek-ver* " LOADED OK."))
(princ)
