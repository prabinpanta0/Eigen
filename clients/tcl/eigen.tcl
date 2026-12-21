# Pure-Tcl (8.6, core only) dense matrix library.
# Matrices are lists of lists of numbers: {{1 2} {3 4}}.
# Literal format: rows by ';', entries by ',' e.g. "1,2;3,4".

namespace eval eigen {
    variable pivotRelTol 1e-12
}

proc eigen::fail {msg} {
    error $msg
}

proc eigen::finite? {v} {
    # Tcl expr parses Inf/NaN spellings; reject non-finite spellings here.
    if {[string match -nocase "*inf*" $v] || [string match -nocase "*nan*" $v]} {
        return 0
    }
    return [expr {[string is double -strict $v] || [string is integer -strict $v]}]
}

# Validate m; return {rows cols} or error. Entries stay as Tcl numbers.
proc eigen::validate {m} {
    if {[llength $m] == 0} { eigen::fail "matrix must be non-empty" }
    set cols -1
    foreach row $m {
        if {[llength $row] == 0} { eigen::fail "matrix rows must be non-empty" }
        if {$cols < 0} {
            set cols [llength $row]
        } elseif {[llength $row] != $cols} {
            eigen::fail "ragged matrix: rows have different lengths"
        }
        foreach v $row {
            if {![eigen::finite? $v]} {
                eigen::fail "matrix entry must be a finite number"
            }
        }
    }
    return [list [llength $m] $cols]
}

proc eigen::shape {r c} { return "${r}x${c}" }

proc eigen::add {a b} {
    lassign [eigen::validate $a] ar ac
    lassign [eigen::validate $b] br bc
    if {$ar != $br || $ac != $bc} {
        eigen::fail "dimension mismatch in add: [eigen::shape $ar $ac] vs [eigen::shape $br $bc]"
    }
    set out {}
    foreach ra $a rb $b {
        set row {}
        foreach x $ra y $rb { lappend row [expr {double($x) + double($y)}] }
        lappend out $row
    }
    return $out
}

proc eigen::sub {a b} {
    lassign [eigen::validate $a] ar ac
    lassign [eigen::validate $b] br bc
    if {$ar != $br || $ac != $bc} {
        eigen::fail "dimension mismatch in sub: [eigen::shape $ar $ac] vs [eigen::shape $br $bc]"
    }
    set out {}
    foreach ra $a rb $b {
        set row {}
        foreach x $ra y $rb { lappend row [expr {double($x) - double($y)}] }
        lappend out $row
    }
    return $out
}

proc eigen::mul {a b} {
    lassign [eigen::validate $a] ar ac
    lassign [eigen::validate $b] br bc
    if {$ac != $br} {
        eigen::fail "dimension mismatch in mul: [eigen::shape $ar $ac] vs [eigen::shape $br $bc]"
    }
    set out {}
    for {set i 0} {$i < $ar} {incr i} {
        set row {}
        for {set j 0} {$j < $bc} {incr j} {
            set s 0.0
            for {set k 0} {$k < $ac} {incr k} {
                set s [expr {$s + double([lindex $a $i $k]) * double([lindex $b $k $j])}]
            }
            lappend row $s
        }
        lappend out $row
    }
    return $out
}

proc eigen::scale {m s} {
    eigen::validate $m
    if {![eigen::finite? $s]} { eigen::fail "scalar must be a finite number" }
    set out {}
    foreach row $m {
        set r {}
        foreach v $row { lappend r [expr {double($v) * double($s)}] }
        lappend out $r
    }
    return $out
}

proc eigen::transpose {m} {
    lassign [eigen::validate $m] r c
    set out {}
    for {set j 0} {$j < $c} {incr j} {
        set row {}
        for {set i 0} {$i < $r} {incr i} { lappend row [lindex $m $i $j] }
        lappend out $row
    }
    return $out
}

proc eigen::requireSquare {m op} {
    lassign [eigen::validate $m] r c
    if {$r != $c} { eigen::fail "$op requires a square matrix, got [eigen::shape $r $c]" }
    return $r
}

# Scale-aware pivot threshold: eps = 1e-12 * max|entry| of the input.
proc eigen::pivotEps {m} {
    variable pivotRelTol
    set scale 0.0
    foreach row $m {
        foreach v $row {
            set av [expr {abs(double($v))}]
            if {$av > $scale} { set scale $av }
        }
    }
    return [expr {$pivotRelTol * $scale}]
}

proc eigen::det {m} {
    set n [eigen::requireSquare $m det]
    set eps [eigen::pivotEps $m]
    set w {}
    foreach row $m {
        set r {}
        foreach v $row { lappend r [expr {double($v)}] }
        lappend w $r
    }
    set result 1.0
    for {set col 0} {$col < $n} {incr col} {
        set pivot $col
        set best [expr {abs([lindex $w $col $col])}]
        for {set r [expr {$col + 1}]} {$r < $n} {incr r} {
            set v [expr {abs([lindex $w $r $col])}]
            if {$v > $best} { set best $v; set pivot $r }
        }
        if {$best <= $eps} { return 0.0 }
        if {$pivot != $col} {
            set tmp [lindex $w $col]
            lset w $col [lindex $w $pivot]
            lset w $pivot $tmp
            set result [expr {-$result}]
        }
        set piv [lindex $w $col $col]
        set result [expr {$result * $piv}]
        for {set r [expr {$col + 1}]} {$r < $n} {incr r} {
            set factor [expr {double([lindex $w $r $col]) / $piv}]
            if {$factor != 0.0} {
                for {set j $col} {$j < $n} {incr j} {
                    lset w $r $j [expr {[lindex $w $r $j] - $factor * [lindex $w $col $j]}]
                }
            }
        }
    }
    if {![eigen::finite? $result]} { eigen::fail "det result must be a finite number" }
    return $result
}

proc eigen::inverse {m} {
    set n [eigen::requireSquare $m inverse]
    set eps [eigen::pivotEps $m]
    # Augmented matrix [m | I]
    set aug {}
    for {set i 0} {$i < $n} {incr i} {
        set row {}
        foreach v [lindex $m $i] { lappend row [expr {double($v)}] }
        for {set j 0} {$j < $n} {incr j} {
            lappend row [expr {$i == $j ? 1.0 : 0.0}]
        }
        lappend aug $row
    }
    set n2 [expr {2 * $n}]
    for {set col 0} {$col < $n} {incr col} {
        set pivot $col
        set best [expr {abs([lindex $aug $col $col])}]
        for {set r [expr {$col + 1}]} {$r < $n} {incr r} {
            set v [expr {abs([lindex $aug $r $col])}]
            if {$v > $best} { set best $v; set pivot $r }
        }
        if {$best <= $eps} { eigen::fail "singular matrix: no inverse exists" }
        if {$pivot != $col} {
            set tmp [lindex $aug $col]
            lset aug $col [lindex $aug $pivot]
            lset aug $pivot $tmp
        }
        set piv [lindex $aug $col $col]
        for {set j 0} {$j < $n2} {incr j} {
            lset aug $col $j [expr {double([lindex $aug $col $j]) / $piv}]
        }
        for {set r 0} {$r < $n} {incr r} {
            if {$r != $col} {
                set factor [lindex $aug $r $col]
                if {$factor != 0.0} {
                    for {set j 0} {$j < $n2} {incr j} {
                        lset aug $r $j [expr {[lindex $aug $r $j] - $factor * [lindex $aug $col $j]}]
                    }
                }
            }
        }
    }
    set out {}
    foreach row $aug { lappend out [lrange $row $n end] }
    eigen::validate $out
    return $out
}

# ---------------------------------------------------------------------------
# Formatting and literal parsing: rows ';', entries ',' e.g. "1,2;3,4".
# ---------------------------------------------------------------------------

proc eigen::formatNumber {v} {
    if {![eigen::finite? $v]} { eigen::fail "value to format must be a finite number" }
    set v [expr {double($v)}]
    if {$v == 0.0} { return "0" }
    if {$v == floor($v) && abs($v) < 1e15} {
        return [::format "%.0f" $v]
    }
    set s [::format "%.12g" $v]
    return $s
}

proc eigen::format {m} {
    eigen::validate $m
    set rows {}
    foreach row $m {
        set parts {}
        foreach v $row { lappend parts [eigen::formatNumber $v] }
        lappend rows [join $parts ","]
    }
    return [join $rows ";"]
}

proc eigen::trim {s} { return [string trim $s] }

proc eigen::parseLiteral {s} {
    set text [eigen::trim $s]
    if {$text eq ""} { eigen::fail "empty matrix literal" }
    # Optional bracketed forms: "[1,2;3,4]" or "[[1,2],[3,4]]".
    if {[string index $text 0] eq "\["} {
        if {![string match "*\]*" $text]} { eigen::fail "malformed bracketed matrix literal" }
        set inner [eigen::trim [string range $text 1 end-1]]
        if {[string index $inner 0] eq "\["} {
            # [[..],[..]] — split inner rows, commas between brackets optional-ish.
            set inner [string map {"] , \[" ";"} $inner] ;# fallback below if no match
            set rowsText [split [string trim $inner " \t\[\]"] ";"]
            # Simpler robust path: extract bracketed groups.
            set groups {}
            foreach part [regexp -all -inline {\[([^\[\]]*)\]} $text] {}
            set all [regexp -all -inline {\[([^\[\]]*)\]} $text]
            if {[llength $all] == 0} { eigen::fail "malformed bracketed matrix literal" }
            set rowsText {}
            foreach segment $all { lappend rowsText [lindex $segment 1] }
            # "[[1,2],[3,4]]" yields groups 1,2 and also inner... verify by count match below.
            set rows {}
            foreach rt $rowsText {
                if {[string trim $rt] eq ""} { eigen::fail "empty row in matrix literal" }
                set row {}
                foreach tok [split $rt ","] {
                    set t [string trim $tok]
                    if {$t eq ""} { eigen::fail "empty entry in matrix literal" }
                    if {![eigen::finite? $t]} { eigen::fail "bad number '$t' in matrix literal" }
                    lappend row [expr {double($t)}]
                }
                lappend rows $row
            }
            eigen::validate $rows
            return $rows
        } else {
            set text $inner
        }
    } elseif {[string first "\[" $text] >= 0 || [string first "\]" $text] >= 0} {
        eigen::fail "malformed matrix literal"
    }
    set rows {}
    foreach rowText [split $text ";"] {
        if {[string trim $rowText] eq ""} { eigen::fail "empty row in matrix literal" }
        set row {}
        foreach tok [split $rowText ","] {
            set t [string trim $tok]
            if {$t eq ""} { eigen::fail "empty entry in matrix literal" }
            if {![eigen::finite? $t]} { eigen::fail "bad number '$t' in matrix literal" }
            lappend row [expr {double($t)}]
        }
        lappend rows $row
    }
    eigen::validate $rows
    return $rows
}

proc eigen::parseScalar {tok} {
    set t [string trim $tok]
    if {![eigen::finite? $t]} { eigen::fail "bad scalar '$tok'" }
    return [expr {double($t)}]
}
