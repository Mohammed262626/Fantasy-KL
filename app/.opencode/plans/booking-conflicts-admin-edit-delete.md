# خطة تنفيذ متبقية: منع تعارض الحجز + شاشة تعديل/حذف المواعيد

الحالة الحالية: **ترحيل قاعدة البيانات مكتمل ومطبق** (`patient_booking_conflicts_and_admin_appt_tools`).

## ما نفّذ (قاعدة البيانات) ✅
- `public.patient_conflict_kind(p_patient_id, p_schedule_id, p_exclude_appointment default null)` — 0 سليم، 1 نفس الطبيب بنفس اليوم، 2 توقيت متعارض مع طبيب مختلف (ضد مواعيد status='booked' فقط).
- `book_appointment` يعيد النشر مع فحص التعارض + رسائل عربية.
- `reschedule_appointment` (المريض) يعيد النشر مع الفحص ضد الشريحة الجديدة، باستثناء الموعد نفسه.
- `admin_reschedule_appointment(p_appointment_id, p_new_schedule_id)` — definer + حارس is_admin/مالك الطبيب، يطبق نفس القواعد، ويحرر الشريحة القديمة ويحجز الجديدة.
- `admin_delete_appointment(p_appointment_id)` — definer + نفس الحارس، يحذف السجل ويحرر الشريحة إذا كان تاريخها >= اليوم.

## متبقي (أسلاك العميل)

### 1) `src/lib/supabase.ts` — بعد `updateAppointmentState`:
```ts
export async function adminRescheduleAppointmentRPC(p: { appointmentId: string; newScheduleId: string }) {
  const { data, error } = await getClient().rpc("admin_reschedule_appointment", { p_appointment_id: p.appointmentId, p_new_schedule_id: p.newScheduleId });
  if (error) throw error; return data;
}
export async function adminDeleteAppointmentRPC(appointmentId: string) {
  const { data, error } = await getClient().rpc("admin_delete_appointment", { p_appointment_id: appointmentId });
  if (error) throw error; return data;
}
```

### 2) `src/app.ts`
- استيراد `adminRescheduleAppointmentRPC, adminDeleteAppointmentRPC` في استيراد supabase (سطر 2).
- `state.adminRows` (سطر 38): إضافة `schedule_id: string;` إلى نوع الصف (متوفر من view).
- في `renderAdminTab` (سطر ~293-303): إضافة خيارين إلى renderAdminView:
  - `onEdit: (row) => void` → يستدعي`openApptEditDialog(row, main)`.
  - `onDelete: async (row) => {...}`: `await adminDeleteAppointmentRPC(row.appointment_id)`، توست «تم الحذف»، `refreshAdminRows()` + `renderAdminTab(main)`.
- دالة جديدة `openApptEditDialog(row, main)`:
  - `const today = localDateISO();` + `end = new Date(Date.now()+14*86400000).toISOString().split("T")[0]`
  - `const slots = await getAvailableSlots(row.doctor_id, today, end)` (موجود مسبقاً في الاستيراد؛ يرجع الحرة فقط)
  - بناء `<dialog id="appt-edit-dialog">` في `document.body`:
    - ملخص: patient_name / doctor_name / التاريخ والوقت الحاليان من row.
    - `<select id="appt-date">` تواريخ فريدة (مرتبة) + `<select id="appt-time">` بتغيير التاريخ يعاد بناء الأوقات (استبعاد `row.schedule_id`).
    - زر حفظ → `adminRescheduleAppointmentRPC({ appointmentId: row.appointment_id, newScheduleId: slotId })` → توست «تم تعديل الموعد» → إغلاق dialog وإزالته → `refreshAdminRows()` + `renderAdminTab(main)`.
    - أخطاء → `showToast(translateAuthError(e), "error")` (رسائل التعارض العربية تمر مباشرة).
    - زر إغلاق/إلغاء.
- ملحوظة: تنسيقات `formatTime/formatArabicDate/escapeHtml` مستوردة بالفعل في app.ts.

### 3) `src/views/admin.ts`
- `Row` type: إضافة `schedule_id: string;`.
- نوع opts: إضافة
  - `onEdit: (row: Row) => void;`
  - `onDelete: (row: Row) => Promise<void>;`
- `actionsHtml`:
  - status='booked': إضافة زر `<button data-edit="...">تعديل</button>` (بالجانب مع اكتمل/لم يحضر/إلغاء).
  - غير محجوز (completed/no_show/cancelled*): استبدال «—` بـ زر `<button data-delete="...">حذف</button>`.
- `renderRows`: أسلاك `data-edit` → `opts.onEdit(row)` (بلا sheet)، و`data-delete` → `confirmSheet` (العنوان «حذف الحجز نهائياً»، التأكيد «حذف نهائي»، الإيقاع danger) ثم `opts.onDelete(row)`.

### 4) التحقق
- `npm run typecheck && npm run build`.
- اختبار RPC يدوي عبر SQL: استدعاء `patient_conflict_kind` على حالة حقيقية، ومحاولة `admin_reschedule_appointment`/`admin_delete_appointment` بمستخدم إداري (خطأ الصلاحية متوقع برا الـ dashboard).
