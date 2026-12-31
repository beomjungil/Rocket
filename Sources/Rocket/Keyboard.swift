import Foundation

extension String {
  // Decode Hangul syllables into physical keys on the Korean two-set keyboard.
  var latinKeys: String {
    let initial = Array("rRseEfaqQtTdwWczxvg")
    let vowel = [
      "k", "o", "i", "O", "j", "p", "u", "P", "h", "hk", "ho", "hl", "y", "n", "nj", "np", "nl",
      "b", "m", "ml", "l",
    ]
    let final = [
      "", "r", "R", "rt", "s", "sw", "sg", "e", "f", "fr", "fa", "fq", "ft", "fx", "fv", "fg", "a",
      "q", "qt", "t", "T", "d", "w", "c", "z", "x", "v", "g",
    ]
    var output = ""
    for c in decomposedStringWithCompatibilityMapping.unicodeScalars {
      let n = Int(c.value)
      switch n {
      case 0x1100...0x1112: output.append(initial[n - 0x1100])
      case 0x1161...0x1175: output += vowel[n - 0x1161]
      case 0x11a8...0x11c2: output += final[n - 0x11a7]
      default: output.unicodeScalars.append(c)
      }
    }
    return output.lowercased()
  }
}
let koreanNames = [
  "Calculator": "계산기", "Safari": "사파리", "Calendar": "캘린더", "Messages": "메시지", "Notes": "메모",
  "Reminders": "미리 알림", "Clock": "시계", "Photos": "사진", "Preview": "미리보기", "Music": "음악",
  "Maps": "지도", "Contacts": "연락처", "System Settings": "시스템 설정", "Mail": "메일", "Weather": "날씨",
  "Terminal": "터미널", "TextEdit": "텍스트 편집기", "Activity Monitor": "활성 상태 보기", "KakaoTalk": "카카오톡",
  "Google Chrome": "크롬", "Figma": "피그마", "ChatGPT": "챗지피티", "Shortcuts": "단축어", "Passwords": "암호",
  "App Store": "앱스토어", "Disk Utility": "디스크 유틸리티", "Screenshot": "스크린샷", "FaceTime": "페이스타임",
]
