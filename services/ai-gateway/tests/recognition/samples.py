"""切题框校准的样张：模型读到的一页（框偏了）和本地文字识别读到的行。"""

from aigateway.recognition.layout import TextLine

WIDTH, HEIGHT = 1000, 1400

MODEL_READ = {
    "questions": [
        {
            "label": "1",
            "type": "solve",
            "stem": "计算下列各式的结果并化简 把答案写在横线上请认真检查",
            "box": [60, 140, 940, 180],
            "confidence": 0.9,
        },
        {
            "label": "2",
            "type": "solve",
            "stem": "一个长方形的周长是三十厘米 长比宽多三厘米求这个长方形的面积",
            "box": [60, 230, 940, 290],
            "confidence": 0.9,
        },
    ]
}

LINES = [
    TextLine((100, 100, 900, 124), "1. 计算下列各式的结果并化简"),
    TextLine((100, 138, 900, 162), "把答案写在横线上请认真检查"),
    TextLine((100, 330, 900, 354), "2. 一个长方形的周长是三十厘米"),
    TextLine((100, 368, 900, 392), "长比宽多三厘米求这个长方形的面积"),
]
