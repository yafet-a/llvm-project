; RUN: opt -passes=loop-simplify,loop-fusion -disable-output -pass-remarks=loop-fusion -pass-remarks-missed=loop-fusion < %s 2>&1 | FileCheck %s

; A read-free loop between two loops that reuse data does not split them
; (reduced from Polyhedron gas_dyn2 lines 407-410).
; CHECK: [no_load_between_reusing_loops]: entry and loop2.preheader: Loops fused
; CHECK: [no_load_between_reusing_loops]: entry and loop3.preheader: Loops fused

; Two consecutive read-free loops between reusing loops also fuse
; (pattern from SPEC CPU2026 722.palm_r salsa_mod).
; CHECK: [two_no_load_between_reusing_loops]: entry and loop2.preheader: Loops fused
; CHECK: [two_no_load_between_reusing_loops]: entry and loop3.preheader: Loops fused
; CHECK: [two_no_load_between_reusing_loops]: entry and loop4.preheader: Loops fused

; A read-free loop is not fused when the loop after it has no reuse with FC0.
; CHECK: [no_load_before_unrelated_loop]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_before_unrelated_loop]: loop2.preheader and loop3.preheader: found 0 cross-loop reused values; configured minimum is 1

; A read-free loop is not fused when the reusing third loop has a different
; trip count and cannot fuse with the merged loop.
; CHECK: [no_load_before_different_trip_count]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_before_different_trip_count]: loop2.preheader and loop3.preheader: Loop trip counts are not the same

; A read-free loop is not fused with FC0 when it overwrites the only value
; that FC2 reads from FC0; instead, FC1 fuses directly with FC2.
; CHECK: [no_load_overwrites_reused_array]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_overwrites_reused_array]: loop2.preheader and loop3.preheader: Loops fused

; A read-free loop is not fused when a backward dependence prevents FC1 from
; fusing with FC2.
; CHECK: [no_load_before_illegal_dep]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_before_illegal_dep]: loop2.preheader and loop3.preheader: Dependencies prevent fusion

; A middle loop that loads memory does not trigger lookahead.
; CHECK: [middle_loop_with_load]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [middle_loop_with_load]: loop2.preheader and loop3.preheader: found 0 cross-loop reused values; configured minimum is 1

; A read-free loop is not fused with FC0 when FC2's preheader has a load that
; can hoist past FC1 but aliases a store in FC0 (so fusing FC0+FC1 would still
; fail to fuse with FC2).
; CHECK: [no_load_before_fc0_preheader_conflict]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_before_fc0_preheader_conflict]: loop2.preheader and loop3.preheader: found 0 cross-loop reused values; configured minimum is 1

; A read-free loop is not fused with FC0 when pulling FC0 into FC2 would block
; an existing beneficial fusion between FC2 and FC3.
; CHECK: [no_load_would_break_downstream_fusion]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_would_break_downstream_fusion]: loop2.preheader and loop3.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_would_break_downstream_fusion]: loop3.preheader and loop4.preheader: Loops fused

; A read-free loop containing a call is not used as a bridge.
; CHECK: [no_load_with_call]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_with_call]: loop2.preheader and loop3.preheader: found 0 cross-loop reused values; configured minimum is 1

; A read-free innermost loop with internal control flow is not used as a bridge.
; CHECK: [no_load_with_branch]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_with_branch]: loop2.preheader and loop3.preheader: found 0 cross-loop reused values; configured minimum is 1

; Lookahead still finds surviving RAR reuse on b[i] when loop2 overwrites the
; RAW-reused array a[i] (collects all reuse candidates before kill-filtering).
; CHECK: [no_load_kills_raw_keeps_rar]: entry and loop2.preheader: Loops fused
; CHECK: [no_load_kills_raw_keeps_rar]: entry and loop3.preheader: Loops fused

; Downstream veto also checks hoisted preheader memory ops in loop4.preheader
; against earlier loops in Chain (loop1).
; CHECK: [no_load_would_break_downstream_preheader_fusion]: entry and loop2.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_would_break_downstream_preheader_fusion]: loop2.preheader and loop3.preheader: found 0 cross-loop reused values; configured minimum is 1
; CHECK: [no_load_would_break_downstream_preheader_fusion]: loop3.preheader and loop4.preheader: Loops fused

; for (i) a[i] = b[i] + 1;
; for (i) c[i] = x;
; for (i) d[i] = a[i] * b[i];
define void @no_load_between_reusing_loops(ptr noalias %a, ptr noalias %b,
                                           ptr noalias %c, ptr noalias %d,
                                           i32 %x, i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %x, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %a.gep3 = getelementptr inbounds i32, ptr %a, i64 %i3
  %a.val3 = load i32, ptr %a.gep3, align 4
  %b.gep3 = getelementptr inbounds i32, ptr %b, i64 %i3
  %b.val3 = load i32, ptr %b.gep3, align 4
  %mul = mul i32 %a.val3, %b.val3
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %mul, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

; for (i) a[i] = b[i] + 1;
; for (i) c[i] = x;
; for (i) e[i] = y;
; for (i) d[i] = a[i] * b[i];
define void @two_no_load_between_reusing_loops(ptr noalias %a, ptr noalias %b,
                                               ptr noalias %c, ptr noalias %d,
                                               ptr noalias %e, i32 %x, i32 %y,
                                               i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %x, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %e.gep = getelementptr inbounds i32, ptr %e, i64 %i3
  store i32 %y, ptr %e.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %loop4.preheader

loop4.preheader:
  br label %loop4

loop4:
  %i4 = phi i64 [ 0, %loop4.preheader ], [ %i4.next, %loop4 ]
  %a.gep4 = getelementptr inbounds i32, ptr %a, i64 %i4
  %a.val4 = load i32, ptr %a.gep4, align 4
  %b.gep4 = getelementptr inbounds i32, ptr %b, i64 %i4
  %b.val4 = load i32, ptr %b.gep4, align 4
  %mul = mul i32 %a.val4, %b.val4
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i4
  store i32 %mul, ptr %d.gep, align 4
  %i4.next = add nuw nsw i64 %i4, 1
  %cmp4 = icmp ult i64 %i4.next, %n
  br i1 %cmp4, label %loop4, label %exit

exit:
  ret void
}

; for (i) a[i] = b[i] + 1;
; for (i) c[i] = x;
; for (i) d[i] = e[i];
define void @no_load_before_unrelated_loop(ptr noalias %a, ptr noalias %b,
                                           ptr noalias %c, ptr noalias %d,
                                           ptr noalias %e, i32 %x, i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %x, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %e.gep = getelementptr inbounds i32, ptr %e, i64 %i3
  %e.val = load i32, ptr %e.gep, align 4
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %e.val, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

; for (i = 0; i < n; ++i) a[i] = b[i] + 1;
; for (i = 0; i < n; ++i) c[i] = x;
; for (i = 0; i < m; ++i) d[i] = a[i] * b[i];
define void @no_load_before_different_trip_count(ptr noalias %a, ptr noalias %b,
                                                 ptr noalias %c, ptr noalias %d,
                                                 i32 %x, i64 %n, i64 %m) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %x, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %a.gep3 = getelementptr inbounds i32, ptr %a, i64 %i3
  %a.val3 = load i32, ptr %a.gep3, align 4
  %b.gep3 = getelementptr inbounds i32, ptr %b, i64 %i3
  %b.val3 = load i32, ptr %b.gep3, align 4
  %mul = mul i32 %a.val3, %b.val3
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %mul, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %m
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

; for (i) a[i] = b[i] + 1;
; for (i) a[i] = x;
; for (i) d[i] = a[i];
define void @no_load_overwrites_reused_array(ptr noalias %a, ptr noalias %b,
                                             ptr noalias %d, i32 %x, i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %a.gep2 = getelementptr inbounds i32, ptr %a, i64 %i2
  store i32 %x, ptr %a.gep2, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %a.gep3 = getelementptr inbounds i32, ptr %a, i64 %i3
  %a.val3 = load i32, ptr %a.gep3, align 4
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %a.val3, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

; for (i) a[i] = b[i] + 1;
; for (i) c[i] = x;
; for (i) d[i] = a[i] + c[i + 1];
define void @no_load_before_illegal_dep(ptr noalias %a, ptr noalias %b,
                                        ptr noalias %c, ptr noalias %d,
                                        i32 %x, i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %x, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %a.gep3 = getelementptr inbounds i32, ptr %a, i64 %i3
  %a.val3 = load i32, ptr %a.gep3, align 4
  %i3.plus1 = add nuw nsw i64 %i3, 1
  %c.gep3 = getelementptr inbounds i32, ptr %c, i64 %i3.plus1
  %c.val3 = load i32, ptr %c.gep3, align 4
  %sum = add i32 %a.val3, %c.val3
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %sum, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

; for (i) a[i] = b[i] + 1;
; for (i) c[i] = e[i] + 1;
; for (i) d[i] = a[i] * b[i];
define void @middle_loop_with_load(ptr noalias %a, ptr noalias %b,
                                   ptr noalias %c, ptr noalias %d,
                                   ptr noalias %e, i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %e.gep = getelementptr inbounds i32, ptr %e, i64 %i2
  %e.val = load i32, ptr %e.gep, align 4
  %add2 = add i32 %e.val, 1
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %add2, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %a.gep3 = getelementptr inbounds i32, ptr %a, i64 %i3
  %a.val3 = load i32, ptr %a.gep3, align 4
  %b.gep3 = getelementptr inbounds i32, ptr %b, i64 %i3
  %b.val3 = load i32, ptr %b.gep3, align 4
  %mul = mul i32 %a.val3, %b.val3
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %mul, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

declare i32 @pure_fn(i64) memory(none) willreturn nounwind

; loop3's preheader loads %a[0], which FC0 writes, so it cannot hoist past FC0
; (nor sink past loop3 since loop3 uses it).
define void @no_load_before_fc0_preheader_conflict(ptr noalias %a,
                                                   ptr noalias %b,
                                                   ptr noalias %c,
                                                   ptr noalias %d, i32 %x,
                                                   i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %x, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  %a0 = load i32, ptr %a, align 4
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %b.gep3 = getelementptr inbounds i32, ptr %b, i64 %i3
  %b.val3 = load i32, ptr %b.gep3, align 4
  %sum = add i32 %b.val3, %a0
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %sum, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

; loop1 writes a[i]; loop4 reads a[i+1] (backward dependence with loop1), while
; loop3 and loop4 reuse d[i] and fuse cleanly on their own.
define void @no_load_would_break_downstream_fusion(ptr noalias %a,
                                                   ptr noalias %b,
                                                   ptr noalias %c,
                                                   ptr noalias %d,
                                                   ptr noalias %e, i32 %x,
                                                   i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %x, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %b.gep3 = getelementptr inbounds i32, ptr %b, i64 %i3
  %b.val3 = load i32, ptr %b.gep3, align 4
  %d.gep3 = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %b.val3, ptr %d.gep3, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %loop4.preheader

loop4.preheader:
  br label %loop4

loop4:
  %i4 = phi i64 [ 0, %loop4.preheader ], [ %i4.next, %loop4 ]
  %d.gep4 = getelementptr inbounds i32, ptr %d, i64 %i4
  %d.val4 = load i32, ptr %d.gep4, align 4
  %i4.plus1 = add nuw nsw i64 %i4, 1
  %a.gep4 = getelementptr inbounds i32, ptr %a, i64 %i4.plus1
  %a.val4 = load i32, ptr %a.gep4, align 4
  %sum4 = add i32 %d.val4, %a.val4
  %e.gep4 = getelementptr inbounds i32, ptr %e, i64 %i4
  store i32 %sum4, ptr %e.gep4, align 4
  %i4.next = add nuw nsw i64 %i4, 1
  %cmp4 = icmp ult i64 %i4.next, %n
  br i1 %cmp4, label %loop4, label %exit

exit:
  ret void
}

; loop2 has no memory reads, but calls a readnone function.
define void @no_load_with_call(ptr noalias %a, ptr noalias %b, ptr noalias %c,
                               ptr noalias %d, i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %v = call i32 @pure_fn(i64 %i2)
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %v, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %a.gep3 = getelementptr inbounds i32, ptr %a, i64 %i3
  %a.val3 = load i32, ptr %a.gep3, align 4
  %b.gep3 = getelementptr inbounds i32, ptr %b, i64 %i3
  %b.val3 = load i32, ptr %b.gep3, align 4
  %mul = mul i32 %a.val3, %b.val3
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %mul, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

; loop2 has no memory reads, but has internal control flow.
define void @no_load_with_branch(ptr noalias %a, ptr noalias %b, ptr noalias %c,
                                 ptr noalias %d, i32 %x, i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2.latch ]
  %even = and i64 %i2, 1
  %is.even = icmp eq i64 %even, 0
  br i1 %is.even, label %loop2.store, label %loop2.latch

loop2.store:
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %x, ptr %c.gep, align 4
  br label %loop2.latch

loop2.latch:
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %a.gep3 = getelementptr inbounds i32, ptr %a, i64 %i3
  %a.val3 = load i32, ptr %a.gep3, align 4
  %b.gep3 = getelementptr inbounds i32, ptr %b, i64 %i3
  %b.val3 = load i32, ptr %b.gep3, align 4
  %mul = mul i32 %a.val3, %b.val3
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %mul, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

; for (i) a[i] = b[i] + 1;
; for (i) a[i] = x;           (kills RAW on a, leaves RAR on b intact)
; for (i) d[i] = a[i] * b[i];
define void @no_load_kills_raw_keeps_rar(ptr noalias %a, ptr noalias %b,
                                         ptr noalias %d, i32 %x, i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %a.gep2 = getelementptr inbounds i32, ptr %a, i64 %i2
  store i32 %x, ptr %a.gep2, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %a.gep3 = getelementptr inbounds i32, ptr %a, i64 %i3
  %a.val3 = load i32, ptr %a.gep3, align 4
  %b.gep3 = getelementptr inbounds i32, ptr %b, i64 %i3
  %b.val3 = load i32, ptr %b.gep3, align 4
  %mul = mul i32 %a.val3, %b.val3
  %d.gep = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %mul, ptr %d.gep, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %exit

exit:
  ret void
}

; loop3 and loop4 can fuse on their own (load a[0] in loop4.preheader hoists
; past loop3), but fusing loop1+loop2 into loop3 would prevent hoisting a[0]
; past loop1's stores to a[i].
define void @no_load_would_break_downstream_preheader_fusion(
    ptr noalias %a, ptr noalias %b, ptr noalias %c, ptr noalias %d,
    ptr noalias %e, i32 %x, i64 %n) {
entry:
  br label %loop1

loop1:
  %i1 = phi i64 [ 0, %entry ], [ %i1.next, %loop1 ]
  %b.gep1 = getelementptr inbounds i32, ptr %b, i64 %i1
  %b.val1 = load i32, ptr %b.gep1, align 4
  %add1 = add i32 %b.val1, 1
  %a.gep1 = getelementptr inbounds i32, ptr %a, i64 %i1
  store i32 %add1, ptr %a.gep1, align 4
  %i1.next = add nuw nsw i64 %i1, 1
  %cmp1 = icmp ult i64 %i1.next, %n
  br i1 %cmp1, label %loop1, label %loop2.preheader

loop2.preheader:
  br label %loop2

loop2:
  %i2 = phi i64 [ 0, %loop2.preheader ], [ %i2.next, %loop2 ]
  %c.gep = getelementptr inbounds i32, ptr %c, i64 %i2
  store i32 %x, ptr %c.gep, align 4
  %i2.next = add nuw nsw i64 %i2, 1
  %cmp2 = icmp ult i64 %i2.next, %n
  br i1 %cmp2, label %loop2, label %loop3.preheader

loop3.preheader:
  br label %loop3

loop3:
  %i3 = phi i64 [ 0, %loop3.preheader ], [ %i3.next, %loop3 ]
  %b.gep3 = getelementptr inbounds i32, ptr %b, i64 %i3
  %b.val3 = load i32, ptr %b.gep3, align 4
  %mul3 = mul i32 %b.val3, 3
  %d.gep3 = getelementptr inbounds i32, ptr %d, i64 %i3
  store i32 %mul3, ptr %d.gep3, align 4
  %i3.next = add nuw nsw i64 %i3, 1
  %cmp3 = icmp ult i64 %i3.next, %n
  br i1 %cmp3, label %loop3, label %loop4.preheader

loop4.preheader:
  %a0 = load i32, ptr %a, align 4
  br label %loop4

loop4:
  %i4 = phi i64 [ 0, %loop4.preheader ], [ %i4.next, %loop4 ]
  %d.gep4 = getelementptr inbounds i32, ptr %d, i64 %i4
  %d.val4 = load i32, ptr %d.gep4, align 4
  %sum4 = add i32 %d.val4, %a0
  %e.gep4 = getelementptr inbounds i32, ptr %e, i64 %i4
  store i32 %sum4, ptr %e.gep4, align 4
  %i4.next = add nuw nsw i64 %i4, 1
  %cmp4 = icmp ult i64 %i4.next, %n
  br i1 %cmp4, label %loop4, label %exit

exit:
  ret void
}
