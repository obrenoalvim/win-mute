<#
.SYNOPSIS
    Friendly point-and-click window for win-mute. Double-click START-GUI.bat
    if you don't want to deal with PowerShell directly.
.NOTES
    Design: dark, calm "utility" look (Fluent-inspired, not a copy) with a single
    teal accent, toggle switches instead of raw checkboxes, and progressive
    disclosure - one big recommended action up front, the full checklist tucked
    behind "Personalizar/Customize" for people who want it. All strings are
    bilingual (English default, PT-BR toggle) - see $S below. CLI stays technical/English.
#>
[CmdletBinding()]
param()

# Re-launch elevated if not already admin - most people double-clicking this aren't.
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    return
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$root = $PSScriptRoot
Get-ChildItem (Join-Path $root 'modules') -Filter '*.ps1' | ForEach-Object { . $_.FullName }
$logPath = Join-Path $root 'logs\applied.json'

function Get-AllTweaks {
    Get-AITweaks
    Get-TelemetryTweaks
    Get-ServiceTweaks
    Get-ScheduledTaskTweaks
    Get-BloatwareTweaks
    Get-PrivacyTweaks
}

$currentOS = Get-WindowsMajor
$buildNumber = Get-WindowsBuildNumber
$tweaks = Get-CompatibleTweaks -Tweaks (Get-AllTweaks) -CurrentOS $currentOS
$safeTweaks = $tweaks | Where-Object { $_.Risk -eq 'Safe' }
$osLabel = if ($currentOS -eq 'Win11') { 'Windows 11' } else { 'Windows 10' }

$riskColor = @{ Safe = '#3DDC97'; Moderate = '#F5A623'; Aggressive = '#F25C54' }
$categoryIcon = @{
    AI = [char]::ConvertFromUtf32(0x1F916); Telemetry = [char]::ConvertFromUtf32(0x1F4E1)
    Services = [char]::ConvertFromUtf32(0x2699); ScheduledTasks = [char]::ConvertFromUtf32(0x1F5D3)
    Bloatware = [char]::ConvertFromUtf32(0x1F9F9); Privacy = [char]::ConvertFromUtf32(0x1F512)
}

# All GUI-visible strings, PT-BR and EN. The CLI (Invoke-WinMute.ps1) stays
# technical/English on purpose - this dictionary only feeds the friendly GUI.
$S = @{
    pt = @{
        tagline = 'Desliga IA, coleta de dados e programas de f\u00e1brica do Windows, num clique.'
        hero_title = 'Prote\u00e7\u00e3o recomendada'
        hero_subtitle = '{0} ajustes sem efeito colateral, prontos pra {1}.'
        hero_button = 'Aplicar agora'
        advanced_label = 'Personalizar ajustes'
        btn_safe = 'Marcar seguros'; btn_all = 'Marcar tudo'; btn_clear = 'Limpar'
        btn_apply = 'Aplicar marcados'; btn_undo = 'Reverter tudo'
        remove_prefix = 'Remover '
        search_label = 'Buscar ajuste'
        search_empty = 'Nenhum ajuste encontrado.'
        risk = @{ Safe = 'Seguro'; Moderate = 'Moderado'; Aggressive = 'Agressivo' }
        category = @{
            AI = 'Intelig\u00eancia Artificial'; Telemetry = 'Telemetria'; Services = 'Servi\u00e7os'
            ScheduledTasks = 'Tarefas agendadas'; Bloatware = 'Programas de f\u00e1brica'; Privacy = 'Privacidade'
        }
        log = @{
            creating_restore = 'Criando ponto de restaura\u00e7\u00e3o...'
            restore_created = 'Ponto de restaura\u00e7\u00e3o criado.'
            restore_failed = 'N\u00e3o foi poss\u00edvel criar o ponto de restaura\u00e7\u00e3o ({0})'
            applying = 'Aplicando {0} - {1}'
            apply_failed = '  Falhou: {0}'
            apply_done = 'Conclu\u00eddo. {0} ajuste(s) aplicado(s).'
            reverting = 'Revertendo {0} - {1}'
            revert_done = 'Revers\u00e3o conclu\u00edda.'
            revert_partial = '{0} ajuste(s) n\u00e3o revertido(s), ainda no registro: {1}'
            nothing_selected = 'Nada selecionado.'
            nothing_to_undo = 'Nada para reverter.'
        }
        tweaks = @{
            AI01 = 'Copilot (assistente de IA)'; AI02 = 'Recall (fotos autom\u00e1ticas da tela)'
            AI03 = 'Click To Do (IA sobre a tela)'; AI04 = 'Cortana'
            AI05 = 'Resultado do Bing na busca do Iniciar'; AI06 = 'Bot\u00e3o do Copilot na barra de tarefas'
            AI07 = 'IA generativa no Paint'; AI08 = 'Destaques de busca (not\u00edcias na caixa de busca)'
            AI09 = 'Sugest\u00e3o de IA ao copiar texto'; AI10 = 'Sugest\u00e3o do Bing na caixa de busca'
            TEL01 = 'N\u00edvel de dados de diagn\u00f3stico (m\u00ednimo)'; TEL02 = 'Servi\u00e7o de telemetria (DiagTrack)'
            TEL03 = 'Servi\u00e7o de notifica\u00e7\u00e3o WAP'; TEL04 = 'ID de publicidade'
            TEL05 = 'Hist\u00f3rico de atividades (Timeline)'; TEL06 = 'Sugest\u00e3o personalizada com seus dados'
            TEL07 = 'Pesquisa de feedback e coleta CEIP'; TEL08 = 'Envio de relat\u00f3rio de erro do Windows'
            TEL09 = 'Coleta do que voc\u00ea digita e escreve \u00e0 m\u00e3o'; TEL10 = 'Apps verem diagn\u00f3stico de outros apps'
            SVC01 = 'Modo demonstra\u00e7\u00e3o de loja'; SVC02 = 'Download autom\u00e1tico de mapas offline'
            SVC03 = 'Servi\u00e7o de fax'; SVC04 = 'Indexa\u00e7\u00e3o da busca do Windows'
            SVC05 = 'Acesso remoto ao registro'; SVC06 = 'Servi\u00e7os do Xbox'
            SVC07 = 'Servi\u00e7o de diagn\u00f3stico autom\u00e1tico'
            TASK01 = 'Tarefa do programa de melhoria (CEIP)'; TASK02 = 'Tarefa de compatibilidade de apps'
            TASK03 = 'Notifica\u00e7\u00e3o pedindo avalia\u00e7\u00e3o do Windows'; TASK04 = 'Telemetria da verifica\u00e7\u00e3o de disco'
            TASK05 = 'Fila de envio de relat\u00f3rio de erro'; TASK06 = 'Monitoramento do Family Safety'
            PRIV01 = 'An\u00fancio no Iniciar e na tela de bloqueio'; PRIV02 = 'Painel de Widgets'
            PRIV03 = 'OneDrive (a sincroniza\u00e7\u00e3o tamb\u00e9m para)'; PRIV04 = 'Rastreamento de localiza\u00e7\u00e3o'
            PRIV05 = 'Apps rodando em segundo plano'; PRIV06 = '\u00c1rea de transfer\u00eancia na nuvem'
            PRIV07 = 'Menu de clique direito cl\u00e1ssico'; PRIV08 = 'Se\u00e7\u00e3o "Recomendados" no Iniciar'
            PRIV09 = '\u00cdcone de Chat/Teams na barra de tarefas'; PRIV10 = 'Instala\u00e7\u00e3o autom\u00e1tica de app patrocinado'
            PRIV11 = 'Grava\u00e7\u00e3o em segundo plano do Game Bar'; PRIV12 = 'Aviso insistente pra atualizar pro Windows 11'
            PRIV13 = '\u00cdcone de Pessoas na barra de tarefas'; PRIV14 = 'Atalho do Edge voltando na \u00e1rea de trabalho'
        }
    }
    en = @{
        tagline = 'Turns off Windows AI, data collection, and factory bloatware, in one click.'
        hero_title = 'Recommended protection'
        hero_subtitle = '{0} tweaks with no downside, ready for {1}.'
        hero_button = 'Apply now'
        advanced_label = 'Customize'
        btn_safe = 'Check safe ones'; btn_all = 'Check all'; btn_clear = 'Clear'
        btn_apply = 'Apply selected'; btn_undo = 'Undo everything'
        remove_prefix = 'Remove '
        search_label = 'Find a tweak'
        search_empty = 'No tweaks found.'
        risk = @{ Safe = 'Safe'; Moderate = 'Moderate'; Aggressive = 'Aggressive' }
        category = @{
            AI = 'AI Features'; Telemetry = 'Telemetry'; Services = 'Services'
            ScheduledTasks = 'Scheduled Tasks'; Bloatware = 'Bloatware'; Privacy = 'Privacy'
        }
        log = @{
            creating_restore = 'Creating restore point...'
            restore_created = 'Restore point created.'
            restore_failed = 'Could not create a restore point ({0})'
            applying = 'Applying {0} - {1}'
            apply_failed = '  Failed: {0}'
            apply_done = 'Done. {0} tweak(s) applied.'
            reverting = 'Reverting {0} - {1}'
            revert_done = 'Undo complete.'
            revert_partial = '{0} tweak(s) not reverted, still in the log: {1}'
            nothing_selected = 'Nothing selected.'
            nothing_to_undo = 'Nothing to undo.'
        }
        tweaks = @{
            AI01 = 'Copilot (AI assistant)'; AI02 = 'Recall (automatic screen snapshots)'
            AI03 = 'Click To Do (AI screen overlay)'; AI04 = 'Cortana'
            AI05 = 'Bing results in Start search'; AI06 = 'Copilot button on the taskbar'
            AI07 = 'Generative AI in Paint'; AI08 = 'Search Highlights (news in the search box)'
            AI09 = 'AI suggestions when copying text'; AI10 = 'Bing suggestions in the search box'
            TEL01 = 'Diagnostic data level (minimum)'; TEL02 = 'Telemetry service (DiagTrack)'
            TEL03 = 'WAP push notification service'; TEL04 = 'Advertising ID'
            TEL05 = 'Activity history (Timeline)'; TEL06 = 'Tailored tips based on your data'
            TEL07 = 'Feedback surveys and CEIP collection'; TEL08 = 'Windows error report submission'
            TEL09 = 'Typing and handwriting data collection'; TEL10 = "Apps reading other apps' diagnostics"
            SVC01 = 'Retail demo mode'; SVC02 = 'Automatic offline map downloads'
            SVC03 = 'Fax service'; SVC04 = 'Windows Search indexing'
            SVC05 = 'Remote registry access'; SVC06 = 'Xbox services'
            SVC07 = 'Automatic diagnostics service'
            TASK01 = 'Customer Experience Improvement tasks'; TASK02 = 'App compatibility tracking tasks'
            TASK03 = '"Rate Windows" notification tasks'; TASK04 = 'Disk-check telemetry task'
            TASK05 = 'Error report queue task'; TASK06 = 'Family Safety monitoring task'
            PRIV01 = 'Ads in Start menu and lock screen'; PRIV02 = 'Widgets board'
            PRIV03 = 'OneDrive (file sync stops too)'; PRIV04 = 'Location tracking'
            PRIV05 = 'Apps running in the background'; PRIV06 = 'Cloud clipboard sync'
            PRIV07 = 'Classic right-click menu'; PRIV08 = '"Recommended" section in Start'
            PRIV09 = 'Chat/Teams icon on the taskbar'; PRIV10 = 'Automatic sponsored app installs'
            PRIV11 = 'Game Bar background recording'; PRIV12 = 'Persistent "upgrade to Windows 11" nag'
            PRIV13 = 'People icon on the taskbar'; PRIV14 = 'Edge desktop shortcut coming back'
        }
    }
}

# The file stays pure ASCII so PowerShell 5.1 reads it right in any code page;
# accents are written as \uXXXX and decoded here.
function Expand-Escapes($node) {
    foreach ($key in @($node.Keys)) {
        if ($node[$key] -is [hashtable]) { Expand-Escapes $node[$key] }
        else { $node[$key] = [regex]::Replace($node[$key], '\\u([0-9a-f]{4})', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) }) }
    }
}
Expand-Escapes $S.pt

function Get-FriendlyName($lang, $t) {
    $strings = $S[$lang]
    if ($strings.tweaks.ContainsKey($t.Id)) { return $strings.tweaks[$t.Id] }
    if ($t.Name -like 'Remove *') { return $strings.remove_prefix + $t.Name.Substring(7) }
    return $t.Name
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Win Mute" Height="780" Width="960" MinWidth="760" MinHeight="560"
        WindowStartupLocation="CenterScreen" Background="#14161A"
        FontFamily="Segoe UI Variable Text, Segoe UI">
    <Window.Resources>
        <SolidColorBrush x:Key="Accent" Color="#3DDC97"/>
        <SolidColorBrush x:Key="AccentDim" Color="#2B9E6E"/>
        <SolidColorBrush x:Key="Card" Color="#1D2025"/>
        <SolidColorBrush x:Key="CardAlt" Color="#22262C"/>
        <SolidColorBrush x:Key="TextMuted" Color="#9AA1AC"/>
        <SolidColorBrush x:Key="Danger" Color="#F25C54"/>

        <Style x:Key="TitleText" TargetType="TextBlock">
            <Setter Property="FontFamily" Value="Segoe UI Variable Display, Segoe UI Semibold"/>
            <Setter Property="FontSize" Value="26"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Foreground" Value="White"/>
        </Style>
        <Style x:Key="SectionHeader" TargetType="TextBlock">
            <Setter Property="FontFamily" Value="Segoe UI Variable Display, Segoe UI Semibold"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Foreground" Value="White"/>
        </Style>
        <Style x:Key="MutedText" TargetType="TextBlock">
            <Setter Property="Foreground" Value="{StaticResource TextMuted}"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="TextWrapping" Value="Wrap"/>
        </Style>

        <!-- Pill button base: rounded, flat, subtle hover -->
        <Style x:Key="PillButtonBase" TargetType="Button">
            <Setter Property="Padding" Value="14,8"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="Bg" CornerRadius="8" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"
                                               Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="Bg" Property="Opacity" Value="0.85"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="Bg" Property="Opacity" Value="0.65"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="GhostButton" TargetType="Button" BasedOn="{StaticResource PillButtonBase}">
            <Setter Property="Background" Value="#2A2E35"/>
            <Setter Property="Foreground" Value="#D6D9DE"/>
        </Style>
        <Style x:Key="PrimaryButton" TargetType="Button" BasedOn="{StaticResource PillButtonBase}">
            <Setter Property="Background" Value="{StaticResource Accent}"/>
            <Setter Property="Foreground" Value="#0A1410"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
        </Style>
        <Style x:Key="DangerButton" TargetType="Button" BasedOn="{StaticResource PillButtonBase}">
            <Setter Property="Background" Value="#2A2020"/>
            <Setter Property="Foreground" Value="{StaticResource Danger}"/>
        </Style>
        <Style x:Key="LangButton" TargetType="Button" BasedOn="{StaticResource PillButtonBase}">
            <Setter Property="Background" Value="#22262C"/>
            <Setter Property="Foreground" Value="{StaticResource Accent}"/>
            <Setter Property="Padding" Value="10,5"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
        </Style>

        <!-- Toggle switch skinned CheckBox -->
        <Style x:Key="ToggleSwitch" TargetType="CheckBox">
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Padding" Value="10,0,0,0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="CheckBox">
                        <StackPanel Orientation="Horizontal">
                            <Border x:Name="Track" Width="38" Height="20" CornerRadius="10" Background="#3A3F47">
                                <Ellipse x:Name="Thumb" Width="14" Height="14" Fill="#DDDDDD" HorizontalAlignment="Left" Margin="3,0,0,0"/>
                            </Border>
                            <ContentPresenter Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
                        </StackPanel>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsChecked" Value="True">
                                <Setter TargetName="Track" Property="Background" Value="{StaticResource Accent}"/>
                                <Setter TargetName="Thumb" Property="HorizontalAlignment" Value="Right"/>
                                <Setter TargetName="Thumb" Property="Margin" Value="0,0,3,0"/>
                                <Setter TargetName="Thumb" Property="Fill" Value="#0A1410"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="CategoryExpander" TargetType="Expander">
            <Setter Property="Foreground" Value="White"/>
            <Setter Property="Margin" Value="0,0,0,8"/>
            <Setter Property="Background" Value="{StaticResource Card}"/>
            <Setter Property="Padding" Value="4"/>
        </Style>
    </Window.Resources>

    <Grid Margin="22">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="110"/>
        </Grid.RowDefinitions>

        <!-- Header -->
        <StackPanel Grid.Row="0" Margin="0,0,0,16">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0" Orientation="Horizontal">
                    <TextBlock Text="&#128737;" FontSize="26" Foreground="{StaticResource Accent}" Margin="0,0,10,0" VerticalAlignment="Center"/>
                    <TextBlock Text="Win Mute" Style="{StaticResource TitleText}" VerticalAlignment="Center"/>
                    <Border Background="#22262C" CornerRadius="12" Padding="10,4" Margin="12,0,0,0" VerticalAlignment="Center">
                        <TextBlock Name="OsBadge" Text="" FontSize="11.5" Foreground="{StaticResource Accent}"/>
                    </Border>
                </StackPanel>
                <Button Name="BtnLang" Grid.Column="1" Content="PT" Style="{StaticResource LangButton}" VerticalAlignment="Center"/>
            </Grid>
            <TextBlock Name="Tagline" Style="{StaticResource MutedText}" Margin="0,6,0,0"/>
        </StackPanel>

        <!-- Hero recommended action -->
        <Border Grid.Row="1" Background="{StaticResource Card}" CornerRadius="14" Padding="20" Margin="0,0,0,16">
            <Border.Effect>
                <DropShadowEffect Color="Black" BlurRadius="24" ShadowDepth="6" Opacity="0.35"/>
            </Border.Effect>
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0" VerticalAlignment="Center">
                    <TextBlock Name="HeroTitle" Style="{StaticResource SectionHeader}" FontSize="17"/>
                    <TextBlock Name="HeroSubtitle" Style="{StaticResource MutedText}" Margin="0,4,0,0"/>
                </StackPanel>
                <Button Name="BtnHeroApply" Grid.Column="1" Style="{StaticResource PrimaryButton}"
                        Padding="22,12" FontSize="14" VerticalAlignment="Center"/>
            </Grid>
        </Border>

        <!-- Personalizar / Customize (advanced, collapsed by default) -->
        <ScrollViewer Grid.Row="2" VerticalScrollBarVisibility="Auto">
            <StackPanel>
                <Expander Name="CustomizeExpander" Foreground="White" IsExpanded="False" Margin="0,0,0,10">
                    <Expander.Header>
                        <TextBlock Name="AdvancedLabel" Style="{StaticResource SectionHeader}"/>
                    </Expander.Header>
                    <StackPanel Margin="0,12,0,0">
                        <StackPanel Margin="0,0,0,12">
                            <TextBlock Name="SearchLabel" Style="{StaticResource MutedText}" Margin="0,0,0,6"/>
                            <TextBox Name="SearchBox" Background="#22262C" Foreground="White" CaretBrush="White"
                                     BorderBrush="#3A3F47" BorderThickness="1" Padding="10,7" FontSize="12.5"
                                     AutomationProperties.LabeledBy="{Binding ElementName=SearchLabel}"/>
                        </StackPanel>
                        <StackPanel Orientation="Horizontal" Margin="0,0,0,12">
                            <Button Name="BtnSafe" Style="{StaticResource GhostButton}" Margin="0,0,8,0"/>
                            <Button Name="BtnAll" Style="{StaticResource GhostButton}" Margin="0,0,8,0"/>
                            <Button Name="BtnNone" Style="{StaticResource GhostButton}" Margin="0,0,16,0"/>
                            <Button Name="BtnApply" Style="{StaticResource PrimaryButton}" Margin="0,0,8,0"/>
                            <Button Name="BtnUndo" Style="{StaticResource DangerButton}"/>
                        </StackPanel>
                        <StackPanel Name="TweaksPanel"/>
                        <TextBlock Name="SearchEmpty" Style="{StaticResource MutedText}" Margin="0,8,0,0" Visibility="Collapsed"/>
                    </StackPanel>
                </Expander>
            </StackPanel>
        </ScrollViewer>

        <!-- Log -->
        <Border Grid.Row="3" Background="#101214" CornerRadius="10" Margin="0,14,0,0" Padding="2">
            <TextBox Name="LogBox" Background="Transparent" Foreground="#9AA1AC" FontFamily="Cascadia Mono, Consolas"
                      FontSize="11.5" BorderThickness="0" Padding="10"
                      IsReadOnly="True" VerticalScrollBarVisibility="Auto" TextWrapping="Wrap"/>
        </Border>
    </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

$osBadge = $window.FindName('OsBadge')
$tagline = $window.FindName('Tagline')
$heroTitle = $window.FindName('HeroTitle')
$heroSubtitle = $window.FindName('HeroSubtitle')
$btnHeroApply = $window.FindName('BtnHeroApply')
$advancedLabel = $window.FindName('AdvancedLabel')
$btnSafe = $window.FindName('BtnSafe')
$btnAll = $window.FindName('BtnAll')
$btnNone = $window.FindName('BtnNone')
$btnApply = $window.FindName('BtnApply')
$btnUndo = $window.FindName('BtnUndo')
$btnLang = $window.FindName('BtnLang')
$panel = $window.FindName('TweaksPanel')
$logBox = $window.FindName('LogBox')
$searchLabel = $window.FindName('SearchLabel')
$searchBox = $window.FindName('SearchBox')
$searchEmpty = $window.FindName('SearchEmpty')
$toggleStyle = $window.Resources['ToggleSwitch']

$script:lang = 'en'
$script:rows = @()
$script:expandedBeforeSearch = $null

function Write-Log($msg) {
    $logBox.AppendText("$msg`r`n")
    $logBox.ScrollToEnd()
}

function Build-TweaksPanel {
    $checkedIds = @($script:rows | Where-Object { $_.Checkbox.IsChecked } | ForEach-Object { $_.Id })
    $panel.Children.Clear()
    $script:rows = @()
    $strings = $S[$script:lang]

    foreach ($group in $tweaks | Group-Object Category) {
        $label = if ($strings.category.ContainsKey($group.Name)) { $strings.category[$group.Name] } else { $group.Name }
        $icon = if ($categoryIcon.ContainsKey($group.Name)) { $categoryIcon[$group.Name] } else { '' }

        $expander = New-Object System.Windows.Controls.Expander
        $expander.Style = $window.Resources['CategoryExpander']
        $expander.Tag = $group.Name
        $header = New-Object System.Windows.Controls.TextBlock
        $header.Text = "$icon  $label  -  $($group.Count)"
        $header.FontSize = 13
        $expander.Header = $header

        $stack = New-Object System.Windows.Controls.StackPanel
        $stack.Margin = '24,8,4,10'

        foreach ($t in $group.Group) {
            $row = New-Object System.Windows.Controls.StackPanel
            $row.Orientation = 'Horizontal'
            $row.Margin = '0,5,0,5'

            $cb = New-Object System.Windows.Controls.CheckBox
            $cb.Style = $toggleStyle
            $cb.Tag = $t
            $cb.VerticalAlignment = 'Center'
            $cb.ToolTip = $t.Description
            $cb.IsChecked = ($t.Id -in $checkedIds)
            $cb.Add_Checked({ Update-ApplyCount })
            $cb.Add_Unchecked({ Update-ApplyCount })

            $label2 = New-Object System.Windows.Controls.TextBlock
            $riskTxt = if ($strings.risk.ContainsKey($t.Risk)) { $strings.risk[$t.Risk] } else { $t.Risk }
            $label2.Text = Get-FriendlyName $script:lang $t
            $label2.Foreground = 'White'
            $label2.FontSize = 12.5
            $label2.VerticalAlignment = 'Center'
            $label2.Margin = '10,0,8,0'
            $label2.ToolTip = $t.Description

            $badge = New-Object System.Windows.Controls.Border
            $badge.Background = [System.Windows.Media.BrushConverter]::new().ConvertFrom('#22262C')
            $badge.CornerRadius = 8
            $badge.Padding = '8,2'
            $badgeText = New-Object System.Windows.Controls.TextBlock
            $badgeText.Text = $riskTxt
            $badgeText.FontSize = 10.5
            $badgeText.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFrom($riskColor[$t.Risk])
            $badge.Child = $badgeText

            [void]$row.Children.Add($cb)
            [void]$row.Children.Add($label2)
            [void]$row.Children.Add($badge)
            [void]$stack.Children.Add($row)
            $script:rows += [PSCustomObject]@{
                Id = $t.Id; Category = $group.Name; Row = $row; Checkbox = $cb
                Fields = @($t.Id, (Get-FriendlyName $script:lang $t), $t.Name, $t.Description, $label)
            }
        }

        $expander.Content = $stack
        [void]$panel.Children.Add($expander)
    }
}

function Get-VisibleRows { $script:rows | Where-Object { $_.Row.Visibility -eq 'Visible' } }

function Update-ApplyCount {
    $count = @($script:rows | Where-Object { $_.Checkbox.IsChecked }).Count
    $label = $S[$script:lang].btn_apply
    $btnApply.Content = if ($count -gt 0) { "$label ($count)" } else { $label }
}

function Update-TweakFilter {
    $query = $searchBox.Text
    $searching = -not [string]::IsNullOrWhiteSpace($query)
    if ($searching -and $null -eq $script:expandedBeforeSearch) {
        $script:expandedBeforeSearch = @{}
        foreach ($expander in $panel.Children) { $script:expandedBeforeSearch[$expander.Tag] = $expander.IsExpanded }
    }
    foreach ($r in $script:rows) {
        $r.Row.Visibility = if (-not $searching -or (Test-TweakMatch $query $r.Fields)) { 'Visible' } else { 'Collapsed' }
    }
    $hits = 0
    foreach ($expander in $panel.Children) {
        $count = @($script:rows | Where-Object { $_.Category -eq $expander.Tag -and $_.Row.Visibility -eq 'Visible' }).Count
        $hits += $count
        $expander.Visibility = if ($count -gt 0) { 'Visible' } else { 'Collapsed' }
        if ($searching) { $expander.IsExpanded = ($count -gt 0) }
        elseif ($null -ne $script:expandedBeforeSearch) { $expander.IsExpanded = $script:expandedBeforeSearch[$expander.Tag] }
    }
    if (-not $searching) { $script:expandedBeforeSearch = $null }
    $searchEmpty.Visibility = if ($searching -and $hits -eq 0) { 'Visible' } else { 'Collapsed' }
}

function Set-Language($newLang) {
    $script:lang = $newLang
    $strings = $S[$newLang]
    $btnLang.Content = if ($newLang -eq 'pt') { 'EN' } else { 'PT' }
    $tagline.Text = $strings.tagline
    $heroTitle.Text = $strings.hero_title
    $heroSubtitle.Text = $strings.hero_subtitle -f $safeTweaks.Count, $osLabel
    $btnHeroApply.Content = $strings.hero_button
    $advancedLabel.Text = $strings.advanced_label
    $searchLabel.Text = $strings.search_label
    $searchEmpty.Text = $strings.search_empty
    $btnSafe.Content = $strings.btn_safe
    $btnAll.Content = $strings.btn_all
    $btnNone.Content = $strings.btn_clear
    $btnUndo.Content = $strings.btn_undo
    Build-TweaksPanel
    Update-TweakFilter
    Update-ApplyCount
}

function Invoke-Tweaks($selected) {
    $strings = $S[$script:lang]
    if (-not $selected -or @($selected).Count -eq 0) { Write-Log $strings.log.nothing_selected; return }

    Write-Log $strings.log.creating_restore
    try {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
        Checkpoint-Computer -Description 'win-mute before changes' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        Write-Log $strings.log.restore_created
    }
    catch { Write-Log ($strings.log.restore_failed -f $_) }

    $log = @(Get-AppliedLog $logPath)
    $logIds = @($log | ForEach-Object { $_.Id })
    $applied = 0

    foreach ($t in $selected) {
        Write-Log ($strings.log.applying -f $t.Id, (Get-FriendlyName $script:lang $t))
        try {
            Invoke-TweakStep $t.Apply
            $applied++
        }
        catch { Write-Log ($strings.log.apply_failed -f $_) }
        if ($t.Id -notin $logIds) { $log += [PSCustomObject]@{ Id = $t.Id; Name = $t.Name; AppliedAt = (Get-Date).ToString('s') } }
    }
    Save-AppliedLog $logPath $log
    Write-Log ($strings.log.apply_done -f $applied)
}

$osBadge.Text = "$osLabel * build $buildNumber"
Set-Language 'en'

$btnLang.Add_Click({ Set-Language $(if ($script:lang -eq 'pt') { 'en' } else { 'pt' }) })
$searchBox.Add_TextChanged({ Update-TweakFilter })
$searchBox.Add_KeyDown({ param($sender, $e) if ($e.Key -eq 'Escape') { $searchBox.Text = ''; $e.Handled = $true } })

$btnSafe.Add_Click({ Get-VisibleRows | ForEach-Object { $_.Checkbox.IsChecked = ($_.Checkbox.Tag.Risk -eq 'Safe') } })
$btnAll.Add_Click({ Get-VisibleRows | ForEach-Object { $_.Checkbox.IsChecked = $true } })
$btnNone.Add_Click({ Get-VisibleRows | ForEach-Object { $_.Checkbox.IsChecked = $false } })

$btnHeroApply.Add_Click({
    $script:rows | Where-Object { $_.Checkbox.Tag.Risk -eq 'Safe' } | ForEach-Object { $_.Checkbox.IsChecked = $true }
    Invoke-Tweaks $safeTweaks
})

$btnApply.Add_Click({
    $selected = $script:rows | Where-Object { $_.Checkbox.IsChecked } | ForEach-Object { $_.Checkbox.Tag }
    Invoke-Tweaks $selected
})

$btnUndo.Add_Click({
    $strings = $S[$script:lang]
    $log = @(Get-AppliedLog $logPath)
    if ($log.Count -eq 0) { Write-Log $strings.log.nothing_to_undo; return }
    $left = @(Undo-AppliedTweak $log $tweaks { param($t) Write-Log ($strings.log.reverting -f $t.Id, (Get-FriendlyName $script:lang $t)) } { param($t, $err) Write-Log ($strings.log.apply_failed -f $err) })
    Save-AppliedLog $logPath $left
    if ($left.Count -gt 0) { Write-Log ($strings.log.revert_partial -f $left.Count, ($left.Id -join ', ')) }
    else { Write-Log $strings.log.revert_done }
})

[void]$window.ShowDialog()
