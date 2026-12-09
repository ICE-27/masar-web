/**
 * Landmarks in the launch cities, searched in the browser with no network call.
 *
 * Parents told us the map "doesn't search for places": OpenStreetMap knows
 * Saudi roads well but very few of the buildings people actually navigate by,
 * and a school name almost never resolves. They also said they would rather
 * give a nearby landmark than an address. So the map search now looks here
 * first — instantly, offline, in both languages — and only then asks
 * OpenStreetMap.
 *
 * Coordinates place the map over the right spot. The parent still drops the
 * exact pin, so a landmark being a street or two out costs nothing.
 */

export type LandmarkKind = "mall" | "hospital" | "university" | "school" | "park" | "mosque" | "stadium" | "landmark" | "transport";

export interface Landmark {
  id: string;
  nameEn: string;
  nameAr: string;
  city: string;
  cityAr: string;
  kind: LandmarkKind;
  lat: number;
  lng: number;
}

export const LANDMARKS: Landmark[] = [
  // ---- Khobar ----
  { id: "l-khobar-corniche", nameEn: "Khobar Corniche", nameAr: "كورنيش الخبر", city: "Khobar", cityAr: "الخبر", kind: "park", lat: 26.2794, lng: 50.2167 },
  { id: "l-mall-dhahran", nameEn: "Mall of Dhahran", nameAr: "الظهران مول", city: "Khobar", cityAr: "الخبر", kind: "mall", lat: 26.3209, lng: 50.1872 },
  { id: "l-rashid-mall", nameEn: "Rashid Mall", nameAr: "الراشد مول", city: "Khobar", cityAr: "الخبر", kind: "mall", lat: 26.2886, lng: 50.1976 },
  { id: "l-othaim-khobar", nameEn: "Al Othaim Mall Khobar", nameAr: "العثيم مول الخبر", city: "Khobar", cityAr: "الخبر", kind: "mall", lat: 26.2553, lng: 50.1983 },
  { id: "l-khobar-water-tower", nameEn: "Khobar Water Tower", nameAr: "برج الماء بالخبر", city: "Khobar", cityAr: "الخبر", kind: "landmark", lat: 26.2854, lng: 50.2088 },
  { id: "l-almana-khobar", nameEn: "Almana General Hospital Khobar", nameAr: "مستشفى المانع العام بالخبر", city: "Khobar", cityAr: "الخبر", kind: "hospital", lat: 26.2831, lng: 50.1994 },
  { id: "l-mohammed-dossary", nameEn: "Mohammed Al Dossary Hospital", nameAr: "مستشفى محمد الدوسري", city: "Khobar", cityAr: "الخبر", kind: "hospital", lat: 26.2745, lng: 50.2034 },
  { id: "l-half-moon", nameEn: "Half Moon Bay", nameAr: "خليج نصف القمر", city: "Khobar", cityAr: "الخبر", kind: "park", lat: 26.0944, lng: 50.1472 },
  { id: "l-causeway", nameEn: "King Fahd Causeway", nameAr: "جسر الملك فهد", city: "Khobar", cityAr: "الخبر", kind: "transport", lat: 26.1869, lng: 50.1419 },

  // ---- Dhahran ----
  { id: "l-kfupm", nameEn: "King Fahd University of Petroleum and Minerals", nameAr: "جامعة الملك فهد للبترول والمعادن", city: "Dhahran", cityAr: "الظهران", kind: "university", lat: 26.3069, lng: 50.1442 },
  { id: "l-ithra", nameEn: "Ithra — King Abdulaziz Center for World Culture", nameAr: "إثراء — مركز الملك عبدالعزيز الثقافي العالمي", city: "Dhahran", cityAr: "الظهران", kind: "landmark", lat: 26.3147, lng: 50.1436 },
  { id: "l-jhah", nameEn: "Johns Hopkins Aramco Healthcare", nameAr: "مستشفى جونز هوبكنز أرامكو", city: "Dhahran", cityAr: "الظهران", kind: "hospital", lat: 26.2831, lng: 50.1142 },
  { id: "l-dhahran-expo", nameEn: "Dhahran Expo", nameAr: "أرض المعارض بالظهران", city: "Dhahran", cityAr: "الظهران", kind: "landmark", lat: 26.2628, lng: 50.1206 },
  { id: "l-aramco-dhahran", nameEn: "Saudi Aramco Headquarters", nameAr: "المقر الرئيسي لأرامكو السعودية", city: "Dhahran", cityAr: "الظهران", kind: "landmark", lat: 26.2896, lng: 50.1108 },

  // ---- Dammam ----
  { id: "l-dammam-corniche", nameEn: "Dammam Corniche", nameAr: "كورنيش الدمام", city: "Dammam", cityAr: "الدمام", kind: "park", lat: 26.4472, lng: 50.1061 },
  { id: "l-marjan-island", nameEn: "Marjan Island", nameAr: "جزيرة المرجان", city: "Dammam", cityAr: "الدمام", kind: "park", lat: 26.4756, lng: 50.1203 },
  { id: "l-king-fahd-park", nameEn: "King Fahd Park", nameAr: "منتزه الملك فهد", city: "Dammam", cityAr: "الدمام", kind: "park", lat: 26.3881, lng: 50.0911 },
  { id: "l-kfsh-dammam", nameEn: "King Fahd Specialist Hospital", nameAr: "مستشفى الملك فهد التخصصي", city: "Dammam", cityAr: "الدمام", kind: "hospital", lat: 26.4042, lng: 50.0869 },
  { id: "l-dammam-medical", nameEn: "Dammam Medical Complex", nameAr: "مجمع الدمام الطبي", city: "Dammam", cityAr: "الدمام", kind: "hospital", lat: 26.4289, lng: 50.1017 },
  { id: "l-iau", nameEn: "Imam Abdulrahman Bin Faisal University", nameAr: "جامعة الإمام عبدالرحمن بن فيصل", city: "Dammam", cityAr: "الدمام", kind: "university", lat: 26.3975, lng: 50.1897 },
  { id: "l-prince-mohammed-airport", nameEn: "King Fahd International Airport", nameAr: "مطار الملك فهد الدولي", city: "Dammam", cityAr: "الدمام", kind: "transport", lat: 26.4712, lng: 49.7979 },
  { id: "l-ettifaq-stadium", nameEn: "Prince Mohammed bin Fahd Stadium", nameAr: "استاد الأمير محمد بن فهد", city: "Dammam", cityAr: "الدمام", kind: "stadium", lat: 26.4206, lng: 50.1211 },
  { id: "l-dammam-station", nameEn: "Dammam Railway Station", nameAr: "محطة قطار الدمام", city: "Dammam", cityAr: "الدمام", kind: "transport", lat: 26.4036, lng: 50.1047 },
  { id: "l-othaim-dammam", nameEn: "Al Othaim Mall Dammam", nameAr: "العثيم مول الدمام", city: "Dammam", cityAr: "الدمام", kind: "mall", lat: 26.3983, lng: 50.0758 },

  // ---- Qatif and Saihat ----
  { id: "l-qatif-corniche", nameEn: "Qatif Corniche", nameAr: "كورنيش القطيف", city: "Qatif", cityAr: "القطيف", kind: "park", lat: 26.5583, lng: 50.0239 },
  { id: "l-qatif-central", nameEn: "Qatif Central Hospital", nameAr: "مستشفى القطيف المركزي", city: "Qatif", cityAr: "القطيف", kind: "hospital", lat: 26.5478, lng: 50.0106 },
  { id: "l-tarout-castle", nameEn: "Tarout Castle", nameAr: "قلعة تاروت", city: "Qatif", cityAr: "القطيف", kind: "landmark", lat: 26.5736, lng: 50.0589 },

  // ---- Jubail ----
  { id: "l-jubail-corniche", nameEn: "Jubail Corniche", nameAr: "كورنيش الجبيل", city: "Jubail", cityAr: "الجبيل", kind: "park", lat: 27.0175, lng: 49.6603 },
  { id: "l-fanateer", nameEn: "Fanateer Beach", nameAr: "شاطئ الفناتير", city: "Jubail", cityAr: "الجبيل", kind: "park", lat: 27.0558, lng: 49.6428 },
  { id: "l-jubail-galleria", nameEn: "Galleria Mall Jubail", nameAr: "جاليريا مول الجبيل", city: "Jubail", cityAr: "الجبيل", kind: "mall", lat: 27.0097, lng: 49.6581 },
  { id: "l-rc-jubail", nameEn: "Royal Commission Jubail", nameAr: "الهيئة الملكية بالجبيل", city: "Jubail", cityAr: "الجبيل", kind: "landmark", lat: 27.0119, lng: 49.6558 },

  // ---- Al Ahsa (Hofuf) ----
  { id: "l-ahsa-mall", nameEn: "Al Ahsa Mall", nameAr: "الأحساء مول", city: "Al Ahsa", cityAr: "الأحساء", kind: "mall", lat: 25.3833, lng: 49.5897 },
  { id: "l-qasr-ibrahim", nameEn: "Ibrahim Palace", nameAr: "قصر إبراهيم", city: "Al Ahsa", cityAr: "الأحساء", kind: "landmark", lat: 25.3689, lng: 49.5897 },
  { id: "l-king-fahd-ahsa", nameEn: "King Fahd Hospital Hofuf", nameAr: "مستشفى الملك فهد بالهفوف", city: "Al Ahsa", cityAr: "الأحساء", kind: "hospital", lat: 25.3747, lng: 49.5861 },
  { id: "l-jawatha", nameEn: "Jawatha Mosque", nameAr: "مسجد جواثا", city: "Al Ahsa", cityAr: "الأحساء", kind: "mosque", lat: 25.4639, lng: 49.7161 },
];
