<html>
<head>
  <meta charset="UTF-8">
  <meta http-equiv="content-type" content="text/html; charset=utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta content="llm-md - a simple, powerful tool to use AI." name="description">
  <meta content="LLM, Markdown, Grammar, BNF" name="keywords">
  <meta content="Hugo O'Connor" name="author">
  <meta content="llm-md - Large Language Model Markdown" property="og:title">
  <meta content="llm-md - a simple, powerful tool to use AI." property="og:description">
  <meta content="documentation" property="og:type">
  <meta content="https://llm.md" property="og:url">
  <meta content="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/209239ed-4b66-4ed6-8d4a-c1fa00d93300/public" property="og:image">
  <meta content="image/avif" property="og:image:type">
  <meta content="1200" property="og:image:width">
  <meta content="630" property="og:image:height">
  <title>◊(let ([title-content (select 'h1 doc)]) 
           (if (txexpr? title-content)
               (->html title-content)
    title-content))</title>
  <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/default.min.css">
  <script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/highlight.min.js"></script>
  <script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/languages/go.min.js"></script>
  <script>hljs.highlightAll();</script>
  
  <!-- Import Funnel Sans font -->
  <link rel="stylesheet" href="https://use.typekit.net/oov2wcw.css">

  <link rel="apple-touch-icon" sizes="57x57" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/0de7a374-eb50-4d62-974d-9baadd359000/public">
  <link rel="apple-touch-icon" sizes="60x60" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/78edc73b-d622-4d01-7d40-167ae5d55000/public">
  <link rel="apple-touch-icon" sizes="72x72" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/2b115e58-4c5f-4fbd-4fb5-71e22ac07100/public">
  <link rel="apple-touch-icon" sizes="76x76" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/f6dad637-f03e-478a-9575-da3894720600/public">
  <link rel="apple-touch-icon" sizes="114x114" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/f1126b51-c04b-4df5-11c1-75cc27762a00/public">
  <link rel="apple-touch-icon" sizes="120x120" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/fa3eb29f-85ed-4757-654d-1cd664622000/public">
  <link rel="apple-touch-icon" sizes="144x144" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/4ceead0c-9e2c-4030-1d85-d7f870e11a00/public">
  <link rel="apple-touch-icon" sizes="152x152" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/598de766-08a7-4c88-b823-3dee25b28100/public">
  <link rel="apple-touch-icon" sizes="180x180" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/e075438d-3d8e-46cc-8799-8e237d9a9b00/public">
  <link rel="icon" type="image/png" sizes="192x192"  href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/48ced0a8-f0f4-4e72-e502-45d9e722c900/public">
  <link rel="icon" type="image/png" sizes="32x32" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/0a52a227-9dd7-48bd-e3b2-e8b7dbe6b800/public">
  <link rel="icon" type="image/png" sizes="96x96" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/9cd4f235-6c10-414d-4acb-93db2b016100/public">
  <link rel="icon" type="image/png" sizes="16x16" href="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/ca726640-ee5c-4097-83ce-0c75e0d91400/public">
  <link rel="manifest" href="https://files.llm.md/manifest.json">
  <meta name="msapplication-TileColor" content="#ffffff">
  <meta name="msapplication-TileImage" content="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/01cc17b0-af1e-4cdc-ed70-ea436d908d00/public">
  <meta name="theme-color" content="#ffffff">
  
  <style>
    :root {
      --black: #000000;
      --white: #FFFFFF;
      --dark-gray: #1A1A1A;
      --medium-gray: #333333;
      --light-gray: #C1BEC1;
      --brand-purple: #7600FF;
      --light-purple: #DBD3FC;
    }
    
    * {
      margin: 0;
      padding: 0;
      box-sizing: border-box;
    }
    
    body { 
      font-family: "funnel-sans", system-ui, -apple-system, sans-serif;
      line-height: 1.5;
      color: var(--dark-gray);
      background-color: var(--white);
      min-height: 100vh;
      display: flex;
      flex-direction: column;
    }
    
    .header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      padding: 1.5rem 2rem;
      background: transparent;
      position: absolute;
      top: 0;
      left: 0;
      right: 0;
      z-index: 100;
    }
    
    .logo {
      height: 40px;
    }
    
    .logo-text {
      color: var(--white);
      font-weight: 600;
      font-size: 1.5rem;
      margin-left: 1rem;
    }
    
    .menu-toggle {
      display: flex;
      flex-direction: column;
      gap: 6px;
      cursor: pointer;
    }
    
    .menu-toggle span {
      height: 2px;
      width: 30px;
      background-color: var(--white);
    }
    
    .hero-image {
      position: relative;
      width: 100%;
      height: 30vh;
      min-height: 100px;
      background: linear-gradient(135deg, var(--brand-purple) 0%, #4b0082 100%);
      overflow: hidden;
    }
    
    .hero-image::before {
      content: '';
      position: absolute;
      top: -50%;
      left: -50%;
      width: 200%;
      height: 200%;
      background: 
        radial-gradient(circle at 30% 70%, rgba(255, 255, 255, 0.1) 0%, transparent 20%),
        radial-gradient(circle at 70% 30%, rgba(255, 255, 255, 0.15) 0%, transparent 25%);
      animation: rotate 30s linear infinite;
    }
    
    @keyframes rotate {
      0% {
        transform: rotate(0deg);
      }
      100% {
        transform: rotate(360deg);
      }
    }
    
    .hero-bg {
      position: absolute;
      top: 0;
      left: 0;
      width: 100%;
      height: 100%;
      background-image: url("https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/e39c48f8-3a1e-4a0f-1e4f-fd99a79cc300/public");
      background-size: cover;
      opacity: 0.7;
    }
    
    .hero-text {
      padding: 3rem 2rem;
      text-align: center;
      background-color: var(--white);
    }
    
    .hero-title {
      font-size: 2.8rem;
      font-weight: 700;
      color: var(--black);
      line-height: 1.2;
      max-width: 800px;
      margin: 0 auto;
    }
    
    .content-wrapper {
      width: 100%;
      background-color: var(--white);
    }
    
    .container {
      max-width: 1200px;
      margin: 0 auto;
      padding: 0;
    }
    
    .content {
      padding: 4rem 2rem;
      max-width: 800px;
      margin: 0 auto;
      width: 100%;
    }
    
    .margin-note { 
      float: right; 
      width: 200px; 
      margin-right: -250px;
      font-size: 0.9em;
      color: var(--medium-gray);
      font-style: italic;
      padding: 1rem;
      background: var(--light-purple);
      border-left: 3px solid var(--brand-purple);
      border-radius: 4px;
      box-shadow: 0 2px 3px var(--medium-gray);;
    }

    pre {
      background: var(--light-purple);
      padding: 1.5rem;
      border-radius: 4px;
      white-space: pre-wrap;
      word-wrap: break-word;
      overflow-wrap: break-word;
      overflow-x: auto;
      max-width: 100%;
      color: var(--white);
      border-left: 4px solid var(--brand-purple);
      margin: 1.5rem 0;
      box-shadow: 0 2px 10px rgba(0,0,0,0.1);
    }

    code {
      font-family: monospace;
      overflow-wrap: break-word;
      word-wrap: break-word;
      white-space: pre-wrap;
    }

    pre code {
      white-space: pre-wrap !important;
    }
    
    h1, h2, h3, h4, h5, h6 {
      color: var(--black);
      font-weight: 700;
      line-height: 1.2;
      letter-spacing: -0.02em;
    }
    
    h1 { 
      font-size: 2.8rem;
      margin: 2rem 0 1.5rem;
      border-bottom: none;
      padding-bottom: 0.5rem;
    }
    
    h2 {
      font-size: 2rem;
      margin: 2rem 0 1rem;
      color: var(--medium-gray);
    }
    
    h3 {
      font-size: 1.6rem;
      margin: 1.8rem 0 1rem;
      color: var(--medium-gray);
    }
    
    p {
      margin-bottom: 1.5rem;
    }
    
    a {
      color: var(--brand-purple);
      text-decoration: none;
      font-weight: 500;
      transition: all 0.2s ease;
    }
    
    a:hover {
      color: #5700c7;
      text-decoration: underline;
    }
    
    blockquote {
      border-left: 4px solid var(--brand-purple);
      padding: 1rem 1.5rem;
      margin: 1.5rem 0;
      background-color: rgba(219, 211, 252, 0.3);
      border-radius: 0 4px 4px 0;
    }
    
    table {
      border-collapse: collapse;
      width: 100%;
      margin: 1.5rem 0;
      border-radius: 4px;
      overflow: hidden;
      box-shadow: 0 2px 8px rgba(0,0,0,0.05);
      overflow-x: auto;
      display: block;
    }
    
    th, td {
      padding: 12px 16px;
      text-align: left;
      border: 1px solid var(--light-gray);
    }
    
    th {
      background-color: var(--brand-purple);
      color: var(--white);
      font-weight: 600;
    }
    
    tr:nth-child(even) {
      background-color: rgba(219, 211, 252, 0.1);
    }
    
    img {
      max-width: 100%;
      height: auto;
      border-radius: 4px;
      display: block;
      margin: 1.5rem 0;
    }
    
    .callout {
      background-color: var(--light-purple);
      border-left: 4px solid var(--brand-purple);
      padding: 1.2rem 1.5rem;
      margin: 1.5rem 0;
      border-radius: 0 4px 4px 0;
      box-shadow: 0 2px 8px rgba(0,0,0,0.05);
    }
    
    /* Feature sections styling */
    .feature-section {
      margin: 3rem 0;
    }
    
    .feature-grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
      gap: 1.5rem;
      margin: 2rem 0;
    }
    
    .feature-card {
      padding: 2rem;
      border-radius: 4px;
      display: flex;
      flex-direction: column;
      align-items: center;
      min-height: 200px;
      box-shadow: 0 4px 12px rgba(0,0,0,0.08);
    }
    
    .feature-card.primary {
      background-color: var(--brand-purple);
      color: var(--white);
    }
    
    .feature-card.dark {
      background-color: var(--black);
      color: var(--white);
    }
    
    .feature-icon {
      margin-bottom: 1.5rem;
      font-size: 2.5rem;
      display: flex;
      justify-content: center;
    }
    
    .feature-title {
      font-weight: 600;
      font-size: 1.2rem;
      text-align: center;
      margin-bottom: 0.5rem;
    }
    
    .footer {
      background-color: var(--black);
      color: var(--white);
      padding: 3rem 2rem;
      text-align: center;
      font-size: 0.9rem;
      width: 100%;
    }
    
    .footer-content {
      max-width: 800px;
      margin: 0 auto;
    }
    
    .footer a {
      color: var(--white);
      font-weight: 500;
    }
    
    .footer a:hover {
      color: var(--light-purple);
    }
    
    /* Enhanced Responsive adjustments */
    @media (max-width: 1200px) {
      .container {
        padding: 0 1rem;
      }
    }
    
    @media (max-width: 900px) {
      .margin-note {
        float: none;
        width: auto;
        margin: 1.5rem 0;
      }
      
      h1 {
        font-size: 2.2rem;
      }
      
      h2 {
        font-size: 1.8rem;
      }
      
      h3 {
        font-size: 1.4rem;
      }
      
      .header {
        padding: 1rem;
      }
      
      .content {
        padding: 3rem 1.5rem;
      }
      
      .hero-image {
        height: 8vh;
        min-height: 60px;
      }
      
      .hero-title {
        font-size: 2.2rem;
      }
      
      pre {
        padding: 1rem;
      }
      
      table {
        font-size: 0.9rem;
      }
      
      th, td {
        padding: 8px 10px;
      }
    }
    
    @media (max-width: 600px) {
      .feature-grid {
        grid-template-columns: 1fr;
      }
      
      h1 {
        font-size: 1.8rem;
      }
      
      .hero-image {
        min-height: 250px;
      }
      
      .hero-text {
        padding: 2rem 1rem;
      }
      
      .hero-title {
        font-size: 1.8rem;
      }
      
      .content {
        padding: 2rem 1rem;
      }
      
      pre {
        font-size: 0.9rem;
      }
      
      .footer {
        padding: 2rem 1rem;
      }
    }
    
    @media (max-width: 400px) {
      .hero-title {
        font-size: 1.5rem;
      }
      
      h1 {
        font-size: 1.5rem;
      }
      
      h2 {
        font-size: 1.3rem;
      }
      
      h3 {
        font-size: 1.1rem;
      }
      
      .logo {
        height: 30px;
      }
      
      .logo-text {
        font-size: 1.2rem;
      }

    .demo-animation {
    max-width: 100%;
    border: 1px solid #ddd;
    border-radius: 4px;
    }
    }
    
  </style>
</head>
<body>
  <!-- Header -->
<div class="header">
    <div style="display: flex; align-items: center;">
      <img src="https://imagedelivery.net/O-SJhBv1S1zUZFvTxrBOhQ/fe06b5b0-4e3e-4693-47b7-9d1971145900/medlogo" alt="llm-md logo" class="logo">
       <div class="logo-text">LLM-MD®</div>
    </div>
    <div class="menu-toggle">
      <span></span>
      <span></span>
      <span></span>
    </div>
</div>

  <!-- Hero Image Section -->
  <div class="hero-image">
    <div class="hero-bg"></div>
  </div>
  
  <!-- Hero Text Section (now below the image with black text on white) -->
  <div class="hero-text">
    <h1 class="hero-title">Build AI workflows with natural language</h1>
  </div>
  
  <!-- Main Content -->
  <div class="content-wrapper">
    <div class="container">
      <div class="content">
        ◊(->html doc #:splice? #t)
      </div>
    </div>
  </div>
  
  <!-- Full-width Footer -->
  <div class="footer">
    <div class="footer-content">
      <p>&copy; 2025 Anuna Research. All rights reserved.</p>
    </div>
  </div>
</body>
</html>
