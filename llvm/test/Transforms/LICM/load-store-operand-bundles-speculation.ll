; RUN: opt -passes='licm<allowspeculation>' -S < %s | FileCheck %s --check-prefix=LICM
; RUN: opt -passes=early-cse -S < %s | FileCheck %s --check-prefix=CSE

; 1. Conditionally executed dereferenceable load hoisted speculatively:
;    bundle MUST be dropped to avoid introducing UB on paths where %cond is false.
; LICM-LABEL: define void @licm_speculate_drops_bundle(
; LICM:       entry:
; LICM-NEXT:    %v = load double, ptr %a, align 8{{$}}
; LICM-NEXT:    br label %loop
define void @licm_speculate_drops_bundle(ptr noalias align 8 dereferenceable(8) %a, ptr noalias %out, i1 %cond, i64 %i, i64 %n) {
entry:
  br label %loop

loop:
  %iv = phi i64 [ 0, %entry ], [ %iv.next, %latch ]
  br i1 %cond, label %then, label %latch

then:
  %v = load double, ptr %a, align 8 [ "array.extents"(ptr %a, i64 150), "array.subscripts"(i64 %i) ]
  %p = getelementptr inbounds double, ptr %out, i64 %iv
  store double %v, ptr %p, align 8
  br label %latch

latch:
  %iv.next = add nuw nsw i64 %iv, 1
  %done = icmp eq i64 %iv.next, %n
  br i1 %done, label %exit, label %loop

exit:
  ret void
}

; 2. Guaranteed-to-execute load with loop-invariant bundle operands hoisted:
;    preserving the bundle is sound because it executed on every entry into the loop.
; LICM-LABEL: define void @licm_guaranteed_preserves_bundle(
; LICM:       entry:
; LICM-NEXT:    %v = load double, ptr %a, align 8 [ "array.extents"(ptr %a, i64 150), "array.subscripts"(i64 %i) ]
; LICM-NEXT:    br label %loop
define void @licm_guaranteed_preserves_bundle(ptr noalias align 8 dereferenceable(8) %a, ptr noalias %out, i64 %i, i64 %n) {
entry:
  br label %loop

loop:
  %iv = phi i64 [ 0, %entry ], [ %iv.next, %loop ]
  %v = load double, ptr %a, align 8 [ "array.extents"(ptr %a, i64 150), "array.subscripts"(i64 %i) ]
  %p = getelementptr inbounds double, ptr %out, i64 %iv
  store double %v, ptr %p, align 8
  %iv.next = add nuw nsw i64 %iv, 1
  %done = icmp eq i64 %iv.next, %n
  br i1 %done, label %exit, label %loop

exit:
  ret void
}

; 3. EarlyCSE merging two loads with differing bundles drops the mismatched bundle.
; CSE-LABEL: define double @earlycse_drops_mismatched_bundle(
; CSE:         %v1 = load double, ptr %a, align 8{{$}}
; CSE-NEXT:    %s = fadd double %v1, %v1
; CSE-NEXT:    ret double %s
define double @earlycse_drops_mismatched_bundle(ptr %a, i64 %i, i64 %j) {
  %v1 = load double, ptr %a, align 8 [ "array.extents"(ptr %a, i64 150), "array.subscripts"(i64 %i) ]
  %v2 = load double, ptr %a, align 8 [ "array.extents"(ptr %a, i64 150), "array.subscripts"(i64 %j) ]
  %s = fadd double %v1, %v2
  ret double %s
}

; 4. EarlyCSE merging two loads with identical bundles preserves the bundle.
; CSE-LABEL: define double @earlycse_preserves_identical_bundle(
; CSE:         %v1 = load double, ptr %a, align 8 [ "array.extents"(ptr %a, i64 150), "array.subscripts"(i64 %i) ]
; CSE-NEXT:    %s = fadd double %v1, %v1
; CSE-NEXT:    ret double %s
define double @earlycse_preserves_identical_bundle(ptr %a, i64 %i) {
  %v1 = load double, ptr %a, align 8 [ "array.extents"(ptr %a, i64 150), "array.subscripts"(i64 %i) ]
  %v2 = load double, ptr %a, align 8 [ "array.extents"(ptr %a, i64 150), "array.subscripts"(i64 %i) ]
  %s = fadd double %v1, %v2
  ret double %s
}
