--[[--
Months, days of the week, hours, durations and numbers in each language of
the interface, as the web writes them (Intl), written out here. Made by
tools/i18n/dates.mjs from the browser's own formats.
]]
local Dates = {}

Dates.FORMATS = {
    ["en"] = {
        months = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" },
        months_short = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" },
        months_narrow = { "J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" },
        weekdays = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" },
        hours = { "12 AM", "1 AM", "2 AM", "3 AM", "4 AM", "5 AM", "6 AM", "7 AM", "8 AM", "9 AM", "10 AM", "11 AM", "12 PM", "1 PM", "2 PM", "3 PM", "4 PM", "5 PM", "6 PM", "7 PM", "8 PM", "9 PM", "10 PM", "11 PM" },
        hour = "%d hr",
        minute = "%d min",
        decimal = ".",
        group = ",",
        week_start = 0,
        group4 = true,
    },
    ["pt-BR"] = {
        months = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro" },
        months_short = { "jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez" },
        months_narrow = { "J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" },
        weekdays = { "dom", "seg", "ter", "qua", "qui", "sex", "sáb" },
        hours = { "0h", "1h", "2h", "3h", "4h", "5h", "6h", "7h", "8h", "9h", "10h", "11h", "12h", "13h", "14h", "15h", "16h", "17h", "18h", "19h", "20h", "21h", "22h", "23h" },
        hour = "%d h",
        minute = "%d min",
        decimal = ",",
        group = ".",
        week_start = 0,
        group4 = true,
    },
    ["es"] = {
        months = { "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre" },
        months_short = { "ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic" },
        months_narrow = { "E", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" },
        weekdays = { "dom", "lun", "mar", "mié", "jue", "vie", "sáb" },
        hours = { "0h", "1h", "2h", "3h", "4h", "5h", "6h", "7h", "8h", "9h", "10h", "11h", "12h", "13h", "14h", "15h", "16h", "17h", "18h", "19h", "20h", "21h", "22h", "23h" },
        hour = "%d h",
        minute = "%d min",
        decimal = ",",
        group = ".",
        week_start = 1,
        group4 = false,
    },
    ["fr"] = {
        months = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre" },
        months_short = { "janv", "févr", "mars", "avr", "mai", "juin", "juil", "août", "sept", "oct", "nov", "déc" },
        months_narrow = { "J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" },
        weekdays = { "dim", "lun", "mar", "mer", "jeu", "ven", "sam" },
        hours = { "00 h", "01 h", "02 h", "03 h", "04 h", "05 h", "06 h", "07 h", "08 h", "09 h", "10 h", "11 h", "12 h", "13 h", "14 h", "15 h", "16 h", "17 h", "18 h", "19 h", "20 h", "21 h", "22 h", "23 h" },
        hour = "%d h",
        minute = "%d min",
        decimal = ",",
        group = " ",
        week_start = 1,
        group4 = true,
    },
    ["de"] = {
        months = { "Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember" },
        months_short = { "Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez" },
        months_narrow = { "J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" },
        weekdays = { "So", "Mo", "Di", "Mi", "Do", "Fr", "Sa" },
        hours = { "00 Uhr", "01 Uhr", "02 Uhr", "03 Uhr", "04 Uhr", "05 Uhr", "06 Uhr", "07 Uhr", "08 Uhr", "09 Uhr", "10 Uhr", "11 Uhr", "12 Uhr", "13 Uhr", "14 Uhr", "15 Uhr", "16 Uhr", "17 Uhr", "18 Uhr", "19 Uhr", "20 Uhr", "21 Uhr", "22 Uhr", "23 Uhr" },
        hour = "%d Std.",
        minute = "%d Min.",
        decimal = ",",
        group = ".",
        week_start = 1,
        group4 = true,
    },
    ["it"] = {
        months = { "gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre" },
        months_short = { "gen", "feb", "mar", "apr", "mag", "giu", "lug", "ago", "set", "ott", "nov", "dic" },
        months_narrow = { "G", "F", "M", "A", "M", "G", "L", "A", "S", "O", "N", "D" },
        weekdays = { "dom", "lun", "mar", "mer", "gio", "ven", "sab" },
        hours = { "0h", "1h", "2h", "3h", "4h", "5h", "6h", "7h", "8h", "9h", "10h", "11h", "12h", "13h", "14h", "15h", "16h", "17h", "18h", "19h", "20h", "21h", "22h", "23h" },
        hour = "%d h",
        minute = "%d min",
        decimal = ",",
        group = ".",
        week_start = 1,
        group4 = false,
    },
    ["ja"] = {
        months = { "1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月" },
        months_short = { "1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月" },
        months_narrow = { "1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月" },
        weekdays = { "日", "月", "火", "水", "木", "金", "土" },
        hours = { "0時", "1時", "2時", "3時", "4時", "5時", "6時", "7時", "8時", "9時", "10時", "11時", "12時", "13時", "14時", "15時", "16時", "17時", "18時", "19時", "20時", "21時", "22時", "23時" },
        hour = "%d 時間",
        minute = "%d 分",
        decimal = ".",
        group = ",",
        week_start = 0,
        group4 = true,
    },
    ["zh-CN"] = {
        months = { "一月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "十二月" },
        months_short = { "1月", "2月", "3月", "4月", "5月", "6月", "7月", "8月", "9月", "10月", "11月", "12月" },
        months_narrow = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12" },
        weekdays = { "周日", "周一", "周二", "周三", "周四", "周五", "周六" },
        hours = { "0时", "1时", "2时", "3时", "4时", "5时", "6时", "7时", "8时", "9时", "10时", "11时", "12时", "13时", "14时", "15时", "16时", "17时", "18时", "19时", "20时", "21时", "22时", "23时" },
        hour = "%d小时",
        minute = "%d分钟",
        decimal = ".",
        group = ",",
        week_start = 1,
        group4 = true,
    },
}

function Dates.format(lang)
    return Dates.FORMATS[lang] or Dates.FORMATS.en
end

return Dates
