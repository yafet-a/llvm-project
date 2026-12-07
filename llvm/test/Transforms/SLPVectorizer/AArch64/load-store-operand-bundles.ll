; RUN: opt -passes=slp-vectorizer -mtriple=aarch64-unknown-linux-gnu -S < %s | FileCheck %s

; Regression test: SLPVectorizer::buildReorderableOperands must skip StoreInst
; operand bundle columns (operand index >= 2) when reordering a store tree.

; CHECK-LABEL: define void @slp_reorder_bundled_stores(
; CHECK:       store <2 x double>
; CHECK:       store <2 x double>
define void @slp_reorder_bundled_stores(ptr noalias %a, ptr noalias %b, i64 %i) {
  %q0 = getelementptr inbounds double, ptr %b, i64 0
  %q1 = getelementptr inbounds double, ptr %b, i64 1
  %q2 = getelementptr inbounds double, ptr %b, i64 2
  %q3 = getelementptr inbounds double, ptr %b, i64 3
  %v0 = load double, ptr %q0, align 8
  %v1 = load double, ptr %q1, align 8
  %v2 = load double, ptr %q2, align 8
  %v3 = load double, ptr %q3, align 8
  %a0 = fadd double %v0, 1.0
  %a1 = fadd double %v1, 2.0
  %a2 = fadd double %v2, 3.0
  %a3 = fadd double %v3, 4.0
  %p0 = getelementptr inbounds double, ptr %a, i64 0
  %p1 = getelementptr inbounds double, ptr %a, i64 1
  %p2 = getelementptr inbounds double, ptr %a, i64 2
  %p3 = getelementptr inbounds double, ptr %a, i64 3
  store double %a3, ptr %p0, align 8 [ "array.extents"(ptr %a, i64 10), "array.subscripts"(i64 %i) ]
  store double %a2, ptr %p1, align 8 [ "array.extents"(ptr %a, i64 10), "array.subscripts"(i64 %i) ]
  store double %a1, ptr %p2, align 8 [ "array.extents"(ptr %a, i64 10), "array.subscripts"(i64 %i) ]
  store double %a0, ptr %p3, align 8 [ "array.extents"(ptr %a, i64 10), "array.subscripts"(i64 %i) ]
  ret void
}
