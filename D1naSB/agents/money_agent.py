# agents/money_agent.py
import webbrowser

def monetize(content_file):
    print("💰 Monetizando contenido...")

    # abre plataformas (puedes automatizar con APIs luego)
    webbrowser.open("https://medium.com")
    webbrowser.open("https://wordpress.com")

    return f"Publicado desde {content_file}"