"""Сборка веб/Android 1.2: build_web_v11.py (база 1.1) + web12.py → Подход.html."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import web12
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_web_v11.py"), encoding="utf-8").read()
src = web12.apply(src)
src = src.replace("""if (IS_ANDROID) { ui.hcOk = nativeCall('healthConnectStatus');""",
                  """if (IS_ANDROID) { const hc = nativeCall('healthConnectStatus'); ui.hcOk = hc === 'granted' ? true : hc === 'unavailable' ? 'unavailable' : false;""")
ns = {"__name__": "build12", "__file__": __file__}
exec(compile(src, "build_web_1.2", "exec"), ns)
ns["build"]()
