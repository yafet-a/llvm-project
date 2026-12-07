; RUN: opt -passes=sroa -verify-each -S %s | FileCheck %s
; RUN: opt -passes='default<O3>' -verify-each -disable-output %s

; A bundle use of the selected pointer must not cause the load to be
; speculated twice, or be mistaken for a load through the pointer.
define i8 @select_bundle_use(i1 %cond) {
; CHECK-LABEL: define i8 @select_bundle_use(
; CHECK: %p = select i1 %cond, ptr %a, ptr %b
; CHECK: %v = load i8, ptr %p, align 1 [ "array.extents"(ptr %p, i64 1) ]
; CHECK: ret i8 %v
  %a = alloca i8
  %b = alloca i8
  store i8 1, ptr %a
  store i8 2, ptr %b
  %p = select i1 %cond, ptr %a, ptr %b
  %v = load i8, ptr %p [ "array.extents"(ptr %p, i64 1) ]
  ret i8 %v
}

define i8 @phi_bundle_use(i1 %cond) {
; CHECK-LABEL: define i8 @phi_bundle_use(
; CHECK: %p = phi ptr
; CHECK: %v = load i8, ptr %p, align 1 [ "array.extents"(ptr %p, i64 1) ]
; CHECK: ret i8 %v
entry:
  %a = alloca i8
  %b = alloca i8
  store i8 1, ptr %a
  store i8 2, ptr %b
  br i1 %cond, label %left, label %right
left:
  br label %merge
right:
  br label %merge
merge:
  %p = phi ptr [ %a, %left ], [ %b, %right ]
  %v = load i8, ptr %p [ "array.extents"(ptr %p, i64 1) ]
  ret i8 %v
}

; Aggregate pre-splitting must select the access use, not the bundle use.
define void @aggregate_store() {
; CHECK-LABEL: define void @aggregate_store(
; CHECK: ret void
  %a = alloca { i8, i16 }
  store { i8, i16 } zeroinitializer, ptr %a [ "array.extents"(ptr %a, i64 1) ]
  ret void
}
