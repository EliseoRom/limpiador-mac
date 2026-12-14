#!/bin/bash
# limpiador-mac · RESUMEN de un escaneo (solo lee).
#
# Uso:  resumen.sh [ARCHIVO_ESCANEO]              → informe en Markdown (tablas, barras, %)
#       resumen.sh --json [ARCHIVO_ESCANEO]       → datos para el panel gráfico
#       resumen.sh --detalle MODULO [ARCHIVO]     → todos los elementos de un módulo
#       resumen.sh --notificar [ARCHIVO]          → aviso de macOS (modo semanal) + Markdown
#       --anterior ARCHIVO                         → comparar con ese escaneo (por defecto, el anterior)
# Sin archivo usa el escaneo más reciente de ~/LimpiadorMac/escaneos/.

source "$(dirname "$0")/comun.sh"

MODO=md; ARCH=""; ANT=""; DET=""
while [ $# -gt 0 ]; do
  case "$1" in
    --json) MODO=json;;
    --notificar) MODO=notificar;;
    --detalle) MODO=detalle; DET="$2"; shift;;
    --anterior) ANT="$2"; shift;;
    -h|--help) sed -n '2,10p' "$0"; exit 0;;
    *) ARCH="$1";;
  esac
  shift
done
[ -z "$ARCH" ] && ARCH=$(ultimo_escaneo)
[ -f "$ARCH" ] || { echo "No hay escaneos todavía. Ejecuta primero escanear.sh" >&2; exit 1; }
if [ -z "$ANT" ]; then
  ANT=$(ls -1 "$LM_DIR/escaneos/"20*.tsv 2>/dev/null | grep -v -e memoria -e duplicados | sort | awk -v a="$ARCH" '$0==a{print prev; exit} {prev=$0}')
fi
[ -n "$ANT" ] && [ -f "$ANT" ] || ANT=/dev/null

LIBRE=$(libre_kb)

if [ "$MODO" = detalle ]; then
  awk -F'\t' -v m="$DET" -v H="$H" '
    function c(p){ if (index(p,H)==1) return "~" substr(p,length(H)+1); return p }
    function hum(k){ if(k>=1048576) return sprintf("%.1f GB",k/1048576); if(k>=1024) return sprintf("%.0f MB",k/1024); return k " KB" }
    $1=="I" && $2==m { print $4 "\t" $3 "\t" c($5) "\t" $6 }' "$ARCH" | sort -t$'\t' -k1,1nr |
  awk -F'\t' 'function hum(k){ if(k>=1048576) return sprintf("%.1f GB",k/1048576); if(k>=1024) return sprintf("%.0f MB",k/1024); return k " KB" }
    BEGIN{ print "| Tamaño | Clase | Elemento | Motivo |"; print "|---:|---|---|---|" }
    { gsub(/\|/,"/"); print "| " hum($1) " | " $2 " | `" $3 "` | " $4 " |"; n++; t+=$1 }
    END{ print ""; print n " elementos · " hum(t) }'
  exit 0
fi

awk -F'\t' -v MODO="$MODO" -v H="$H" -v LIBRE="$LIBRE" -v ANT="$ANT" -v ARCH="$ARCH" '
function c(p){ if (index(p,H)==1) return "~" substr(p,length(H)+1); if (p ~ /^ACCION:/) return "acción: " substr(p,8); return p }
function hum(k){ if (k<0) return "-" hum(-k); if(k>=1048576) return sprintf("%.1f GB",k/1048576); if(k>=1024) return sprintf("%.0f MB",k/1024); return sprintf("%d KB",k) }
function gb(k){ return sprintf("%.2f", k/1048576) }
function barra(v,max,ancho,  n,s,i){ n=(max>0)?int(v/max*ancho+0.5):0; if(v>0&&n==0)n=1; s=""; for(i=0;i<n;i++)s=s "█"; for(;i<ancho;i++)s=s "░"; return s }
function pct(v,t){ return (t>0)?sprintf("%d%%", v*100/t+0.5):"0%" }
function esc(s){ gsub(/\\/,"\\\\",s); gsub(/"/,"\\\"",s); gsub(/</,"\\u003c",s); gsub(/>/,"\\u003e",s); gsub(/\t/," ",s); return s }
function celda(s){ gsub(/\|/,"/",s); return s }
function rec(p,cat,txt){ nrec++; RP[nrec]=p; RCAT[nrec]=cat; RT[nrec]=txt }
function semaforo(v,amarillo,rojo){ return (v>=rojo) ? "🔴" : (v>=amarillo) ? "🟡" : "🟢" }
function semaforo_inv(v,amarillo,rojo){ return (v<=rojo) ? "🔴" : (v<=amarillo) ? "🟡" : "🟢" }
function navegador(n){ return (n ~ /Chrome|Brave|Edge|Opera|Vivaldi|Arc|Chromium/) }
function pad(s,n,  t,x){ t=s; x=gsub(/[\200-\277]/,"",t); return sprintf("%-" (n+x) "s", s) }
function qn(g,k){ return ((g,k) in Q) ? Q[g,k]+0 : -1 }
BEGIN{
  split("sistema navegadores instaladores desarrollo restos duplicados grandes", ORD, " "); NO=7
  NOM["sistema"]="Basura del sistema"; NOM["navegadores"]="Navegadores"; NOM["instaladores"]="Instaladores";
  NOM["desarrollo"]="Desarrollo"; NOM["restos"]="Restos de apps"; NOM["duplicados"]="Duplicados"; NOM["grandes"]="Grandes y viejos"
  # escaneo anterior: totales por módulo y mapa
  if (ANT != "/dev/null") {
    while ((getline l < ANT) > 0) { split(l, f, "\t")
      if (f[1]=="I") { pt[f[2]] += f[4]; if (f[3]!="MANTENER") prec[f[2]] += f[4] }
      else if (f[1]=="M") pm[f[3]] = f[2]
      else if (f[1]=="D" && f[3]=="fecha") pfecha = f[4]
      else if (f[1]=="D" && f[3]=="disco_libre_kb") plibre = f[4] }
  }
}
$1=="I" { m=$2; k=$4+0; tot[m,$3]+=k; tt[m]+=k; n[m]++; ni++
          N[m]++; IK[m,N[m]]=k; IC[m,N[m]]=$3; IP[m,N[m]]=$5; IM[m,N[m]]=$6 }
$1=="X" { nx++; X[nx]=$2 "\t" $3 "\t" $4 }
$1=="A" { na++; A[na]=$3 "\t" $4 "\t" $5; nal[$3]++ }
$1=="D" { D[$2,$3]=$4; if ($3=="se_actualiza_sola") { nsola++; SOLA[nsola]=$4; next }
          if ($2!="escaneo" && $3!="app" && $3 !~ /^top_/) { nd++; DD[nd]=$2 "\t" $3 "\t" $4 }
          if ($3=="top_cpu") TC[++ntc]=$4; if ($3=="top_ram") TR[++ntr]=$4; if ($3=="app") napps++ }
$1=="M" { nm++; MK[nm]=$2+0; MP[nm]=$3 }
$1=="S" { ns++; S[ns]=$2 "\t" $3 "\t" $4 "\t" $5 "\t" $6 }
$1=="T" { nt++; T[nt]=$2 "\t" $3 }
$1=="E" { ne++; E[ne]=$2 "\t" $4 "\t" $5 "\t" $3 }
$1=="R" { nr++; R[nr]=$2 "\t" $3 "\t" $4 }
$1=="U" { nu++; UF[nu]=$2; UN[nu]=$3; UA[nu]=$4; UV[nu]=$5; UI[nu]=$6; UC[nu]=$7; UO[nu]=$8; uc[$7]++; if ($2=="macOS") umac++ }
$1=="Q" { Q[$2,$3]=$4; QT[$2,$3]=$5; hayQ=1 }
$1=="P" { np++; PN[np]=$2; PR[np]=$3+0; PC[np]=$4+0; PK[np]=$5+0; PW[np]=$6+0; PT[np]=($7=="sistema") ? "sistema" : "app" }
$1=="G" { ng++; GK[ng]=$3*($4-1); GL[ng]=$0 }
END{
  total=D["escaneo","disco_total_kb"]+0; libre=(LIBRE>0)?LIBRE:D["escaneo","disco_libre_kb"]+0
  usado=total-libre
  # "grandes" no suma al recuperable: esos archivos solo los decide el usuario
  for (i=1;i<=NO;i++){ m=ORD[i]; r=tot[m,"SEGURO"]+tot[m,"REVISAR"]; if (r>maxr) maxr=r; man+=tot[m,"MANTENER"]
    if (m=="grandes") { gdec=tot[m,"REVISAR"]; continue }
    seg+=tot[m,"SEGURO"]; rev+=tot[m,"REVISAR"] }
  recup=seg+rev
  plibre_pct=(total>0)?libre*100/total:0
  # ---------------- recomendaciones (1 = alta, 2 = media, 3 = baja) y puntuación de salud (0-100)
  pts=100
  if (plibre_pct<10) { pts-=25; rec(1,"Disco",sprintf("Queda solo %d%% libre en el disco. macOS necesita entre 15%% y 20%% libre para la memoria virtual y las actualizaciones: libera espacio cuanto antes.", plibre_pct)) }
  else if (plibre_pct<15) { pts-=15; rec(2,"Disco",sprintf("El disco tiene %d%% libre; conviene tener al menos 15-20%%.", plibre_pct)) }
  else if (plibre_pct<20) pts-=6
  if (seg>=1048576) rec((seg>=10485760 || plibre_pct<15) ? 1 : 2, "Limpieza", sprintf("Limpia lo SEGURO: libera %s sin riesgo (cachés que las apps vuelven a crear).", hum(seg)))
  if (tot["duplicados","REVISAR"]>=524288) rec(2,"Limpieza",sprintf("Revisa los duplicados: %s en copias idénticas (van a la Papelera, no se borran).", hum(tot["duplicados","REVISAR"])))
  if (gdec>=10485760) rec(3,"Limpieza",sprintf("Hay %s en archivos grandes o viejos que solo tú puedes decidir (ver Grandes y viejos).", hum(gdec)))
  if (seg>=20971520) pts-=5

  dias=qn("sistema","dias_encendida")
  if (dias>=14) { pts-=6; rec(1,"Hábitos",sprintf("Reinicia la Mac: lleva %d días encendida. Reiniciar vacía la memoria de intercambio, cierra procesos colgados y termina de instalar actualizaciones.", dias)) }
  else if (dias>=7) { pts-=3; rec(2,"Hábitos",sprintf("Lleva %d días sin reiniciar: reiníciala esta semana.", dias)) }

  swap=qn("ram","swap_gb"); pres=qn("ram","presion")
  top_ram=""; for (i=1;i<=np && i<=3;i++) top_ram=top_ram (i>1?", ":"") PN[i] " (" sprintf("%.1f GB", PR[i]/1024) ")"
  if (swap>=8 && pres<2) { pts-=8; rec(2,"Memoria",sprintf("Hay %.1f GB de memoria pasada al disco (swap): en algún momento la RAM no alcanzó, aunque ahora la presión es normal. Reiniciar la vacía; si vuelve a crecer, cierra lo que más ocupa: %s.", swap, top_ram)) }
  else if (swap>=8 || pres==4) { pts-=15; rec(1,"Memoria",sprintf("La memoria no alcanza: hay %.1f GB pasados al disco (swap) y la presión es %s. Cierra lo que no uses —lo que más ocupa: %s— y reinicia.", swap, (pres==4?"crítica":pres==2?"alta":"normal"), top_ram)) }
  else if (swap>=2 || pres==2) { pts-=8; rec(2,"Memoria",sprintf("La Mac está usando %.1f GB de disco como memoria (swap). Cierra apps y pestañas que no uses; lo que más ocupa: %s.", swap, top_ram)) }
  for (i=1;i<=np;i++){
    if (PR[i]>=3072 && navegador(PN[i])) rec(2,"Memoria",sprintf("%s usa %.1f GB entre %d procesos: cierra pestañas que no uses y activa Ajustes > Rendimiento > Ahorro de memoria del navegador.", PN[i], PR[i]/1024, PK[i]))
    else if (PR[i]>=4096) rec(2,"Memoria",sprintf("%s usa %.1f GB de memoria: si no lo estás usando, ciérralo.", PN[i], PR[i]/1024))
    if (PN[i]=="kernel_task" && PC[i]>=50) rec(1,"Temperatura","kernel_task está usando mucha CPU: es la forma en que macOS frena la Mac cuando se calienta. Deja que se enfríe y revisa qué app la exige.")
    else if (PN[i]=="WindowServer" && PC[i]>=15) rec(3,"Rendimiento",sprintf("WindowServer (el que dibuja la pantalla) usa %.0f%% de CPU. Muchas ventanas abiertas, pantallas externas o adaptadores DisplayLink lo suben; ayuda activar Ajustes > Accesibilidad > Pantalla > Reducir transparencia.", PC[i]))
    else if (PC[i]>=60 && PT[i]=="sistema" && PN[i] !~ /^(mds|mds_stores|mdworker_shared)$/) rec(3,"Rendimiento",sprintf("%s (proceso interno de macOS, no se cierra) usa %.0f%% de CPU. Suele ser pasajero (tras actualizar, sincronizar o iniciar sesión); si sigue así más de un par de horas, reinicia la Mac.", PN[i], PC[i]))
    else if (PC[i]>=60 && PT[i]=="app") rec(2,"Rendimiento",sprintf("%s está usando %.0f%% de CPU ahora mismo. Si no estás haciendo algo pesado con ella, ciérrala y vuelve a abrirla.", PN[i], PC[i]))
    if (PN[i] ~ /^(mds|mds_stores|mdworker_shared)$/ && PC[i]>=40) rec(3,"Rendimiento","Spotlight está indexando el disco y usa CPU; termina solo. Si pasa siempre, se puede reindexar (mantenimiento opcional).")
  }
  if (qn("sistema","apps_abiertas")>=15) rec(3,"Rendimiento",sprintf("Tienes %d apps abiertas: cerrar las que no usas libera memoria y batería.", qn("sistema","apps_abiertas")))

  tch=qn("temp","chip_max"); tbat=qn("temp","bateria_max"); pterm=qn("temp","presion_termica")
  if (pterm>=2 || tch>=100) { pts-=12; rec(1,"Temperatura",sprintf("La Mac se está calentando (%s): baja su velocidad para enfriarse. Ciérrale apps pesadas, déjala sobre una superficie dura y limpia las rejillas.", (tch>0?tch " °C en el chip":"presión térmica alta"))) }
  else if (pterm==1 || tch>=90) { pts-=6; rec(2,"Temperatura",sprintf("El chip está tibio (%d °C). Es normal con trabajo pesado; si pasa en reposo, revisa qué app usa CPU.", tch)) }
  if (tbat>=40) { pts-=4; rec(2,"Batería",sprintf("La batería está a %d °C: el calor la desgasta. Evita usarla sobre la cama o tela y no la dejes al sol.", tbat)) }

  bs=qn("bateria","salud_pct"); bc=qn("bateria","ciclos")
  if (bs>0 && bs<80) { pts-=10; rec(1,"Batería",sprintf("La batería conserva %d%% de su capacidad original: Apple recomienda cambiarla por debajo de 80%%.", bs)) }
  if (bc>=1000) rec(2,"Batería",sprintf("La batería tiene %d ciclos (Apple la da por buena hasta 1000).", bc))
  if (qn("bateria","enchufada")==1) rec(3,"Batería","Si la Mac pasa casi siempre enchufada, deja activada la Carga optimizada (Ajustes > Batería > ⓘ): mantiene la carga cerca del 80% y alarga la vida de la batería.")

  if (umac>0) { pts-=8; rec(1,"Actualizaciones","Hay una actualización de macOS pendiente: instálala (trae arreglos de seguridad). Haz antes un respaldo si es una versión nueva.") }
  if (uc["RECOMENDADA"]-umac>0) { pts-=(uc["RECOMENDADA"]>10?5:3); rec(2,"Actualizaciones",sprintf("Hay %d actualizaciones recomendadas de apps y programas: elige cuáles instalar (actualizar.sh).", uc["RECOMENDADA"]-umac)) }
  if (uc["REVISAR"]>0) rec(3,"Actualizaciones",sprintf("%d actualizaciones son de versión mayor (pueden cambiar cómo funciona la app o ser de pago): revísalas antes.", uc["REVISAR"]))

  for (i=1;i<=na;i++){ split(A[i],a,"\t")
    if (a[1]=="ALTA") { pts-=15; rec(1,"Seguridad",a[2]) }
    else if (a[1]=="MEDIA") { pts-=4; if (a[2] !~ /Time Machine/) rec(2,"Seguridad",a[2]) } }
  if (D["salud","time_machine"] ~ /NO configurado/) rec(1,"Respaldo","Configura Time Machine con un disco externo: hoy no hay respaldo de la Mac. Es lo más importante antes de limpiar o actualizar a fondo.")
  if (D["proteccion","firewall"] ~ /disabled/) rec(3,"Seguridad","Activa el firewall si usas Wi-Fi públicas: Ajustes > Red > Firewall.")
  for (i=1;i<=ns;i++){ split(S[i],a,"\t"); if (a[1]=="inicio de sesión") nini++; else if (a[5]=="activo") nact++ }
  if (nini>=6) rec(2,"Rendimiento",sprintf("Se abren %d apps al iniciar sesión: quita las que no necesitas desde el arranque (Ajustes > General > Ítems de inicio).", nini))
  if (nact>=15) rec(3,"Rendimiento",sprintf("Hay %d servicios de otras apps corriendo en segundo plano: revisa la lista y desactiva los de apps que ya no usas.", nact))

  rec(3,"Hábitos","Reinicia la Mac una vez por semana. No hace falta apagarla cada noche (en reposo gasta muy poco); apágala del todo si no la vas a usar 2-3 días o más, o para viajar.")
  rec(3,"Hábitos","Mantén al menos 15-20% del disco libre y repite este escaneo una vez al mes (o activa el escaneo semanal, que solo avisa).")

  if (pts<0) pts=0; if (pts>100) pts=100
  estado=(pts>=80) ? "bueno" : (pts>=60) ? "regular" : "malo"

  if (MODO=="notificar") {
    msg=sprintf("Salud %d/100. Puedes liberar %s sin riesgo; %d actualizaciones pendientes.", pts, hum(seg), nu)
    if (ANT!="/dev/null") { dif=recup-(pseg_rev_total()); }
    system("osascript -e \"display notification \\\"" msg " Pídele a Claude: limpia mi Mac\\\" with title \\\"Limpiador Mac\\\" subtitle \\\"Escaneo semanal (no se borró nada)\\\"\" >/dev/null 2>&1")
  }

  if (MODO=="json") {
    printf "{\"fecha\":\"%s\",\"estado\":\"%s\",\"disco\":{\"total_gb\":%s,\"usado_gb\":%s,\"libre_gb\":%s},", esc(D["escaneo","fecha"]), estado, gb(total), gb(usado), gb(libre)
    printf "\"recuperable\":{\"seguro_gb\":%s,\"revisar_gb\":%s,\"decidir_gb\":%s,\"mantener_gb\":%s},", gb(seg), gb(rev), gb(gdec), gb(man)
    printf "\"alertas\":{\"alta\":%d,\"media\":%d,\"info\":%d},\"puntuacion\":%d,", nal["ALTA"], nal["MEDIA"], nal["INFO"], pts
    if (hayQ) {
      printf "\"recursos\":{\"cpu_uso\":%s,\"cpu_nucleos\":%s,\"cpu_modelo\":\"%s\",", qn("cpu","uso_pct"), qn("cpu","nucleos"), esc(QT["cpu","modelo"])
      printf "\"ram_total\":%s,\"ram_apps\":%s,\"ram_sistema\":%s,\"ram_comprimida\":%s,\"ram_cache\":%s,\"ram_libre\":%s,\"ram_disponible_pct\":%s,\"ram_presion\":%s,\"swap\":%s,", qn("ram","total_gb"), qn("ram","apps_gb"), qn("ram","cableada_gb"), qn("ram","comprimida_gb"), qn("ram","cache_gb"), qn("ram","libre_gb"), qn("ram","libre_pct"), qn("ram","presion"), qn("ram","swap_gb")
      printf "\"temp_chip\":%s,\"temp_chip_max\":%s,\"temp_ssd\":%s,\"temp_bateria\":%s,\"presion_termica\":%s,", qn("temp","chip"), qn("temp","chip_max"), qn("temp","ssd"), qn("temp","bateria"), qn("temp","presion_termica")
      printf "\"bateria_salud\":%s,\"bateria_ciclos\":%s,\"bateria_carga\":%s,\"dias_encendida\":%s,\"procesos\":%s,\"apps_abiertas\":%s,\"inicio\":%d,\"servicios\":%d},", qn("bateria","salud_pct"), qn("bateria","ciclos"), qn("bateria","carga_pct"), qn("sistema","dias_encendida"), qn("sistema","procesos"), qn("sistema","apps_abiertas"), nini, nact
      printf "\"apps\":["; for (i=1;i<=np && i<=10;i++) printf "%s{\"nombre\":\"%s\",\"ram_mb\":%d,\"cpu\":%.1f,\"energia\":%.1f,\"procesos\":%d}", (i>1?",":""), esc(PN[i]), PR[i], PC[i], PW[i], PK[i]; printf "],"
    }
    printf "\"recomendaciones\":["; k=0
    for (p=1;p<=3;p++) for (i=1;i<=nrec;i++) if (RP[i]==p) printf "%s{\"prioridad\":%d,\"categoria\":\"%s\",\"texto\":\"%s\"}", (k++?",":""), p, RCAT[i], esc(RT[i])
    printf "],\"actualizaciones\":{\"total\":%d,\"recomendadas\":%d,\"revisar\":%d,\"macos\":%d,\"solas\":%d},", nu, uc["RECOMENDADA"], uc["REVISAR"], umac, nsola
    printf "\"modulos\":["
    sep=""
    for (i=1;i<=NO;i++){ m=ORD[i]; if (!n[m]) continue
      printf "%s{\"id\":\"%s\",\"nombre\":\"%s\",\"seguro_gb\":%s,\"revisar_gb\":%s,\"mantener_gb\":%s,\"elementos\":%d,\"top\":[", sep, m, NOM[m], gb(tot[m,"SEGURO"]), gb(tot[m,"REVISAR"]), gb(tot[m,"MANTENER"]), n[m]
      sep=","; s2=""
      delete usado_i
      for (t=1;t<=6;t++){ b=0; bk=-1; for (j=1;j<=N[m];j++) if (!((m,j) in usado_i) && IC[m,j]!="MANTENER" && IK[m,j]>bk){bk=IK[m,j]; b=j}
        if (!b) break; usado_i[m,b]=1
        printf "%s{\"ruta\":\"%s\",\"gb\":%s,\"clase\":\"%s\",\"motivo\":\"%s\"}", s2, esc(c(IP[m,b])), gb(IK[m,b]), IC[m,b], esc(IM[m,b]); s2="," }
      printf "]}" }
    printf "]}\n"
    exit
  }

  # ------------------------------------------------ Markdown
  print "# Escaneo de la Mac · " D["escaneo","fecha"]
  print ""
  printf "**Salud de la Mac: %d/100 (%s)** %s · Disco: %s usados de %s · **libre %s (%d%%)**\n\n", pts, toupper(estado), barra(pts,100,20), hum(usado), hum(total), hum(libre), plibre_pct+0.5
  if (ni) printf "**Se puede recuperar: %s** → %s SEGURO + %s REVISAR\n\n", hum(recup), hum(seg), hum(rev)
  if (gdec>0) printf "Además hay %s en archivos grandes o viejos que solo tú puedes decidir, y %s de material de trabajo marcado MANTENER (no se toca).\n\n", hum(gdec), hum(man)
  printf "Alertas de seguridad: %d altas · %d medias · %d informativas\n\n", nal["ALTA"], nal["MEDIA"], nal["INFO"]
  if (D["escaneo","acceso_total_disco"]=="no") print "_La terminal no tiene Acceso total al disco: algunas carpetas protegidas no se midieron (ver “No se pudo revisar”)._\n"

  print "## Disco"
  print "```"
  printf "Usado      %s  %s\n", barra(usado-recup, total, 40), hum(usado-recup)
  if (ni) printf "Liberable  %s  %s (%s del disco)\n", barra(recup, total, 40), hum(recup), pct(recup,total)
  printf "Libre      %s  %s (%s)\n", barra(libre, total, 40), hum(libre), pct(libre,total)
  print "```"
  print ""
  if (nrec) { print "## Lo que se puede optimizar (ordenado por impacto)"
    for (p=1;p<=3;p++){ L=(p==1)?"🔴 Alta":(p==2)?"🟡 Media":"🟢 Baja"; h=0
      for (i=1;i<=nrec;i++) if (RP[i]==p) { if (!h) { print "\n**" L "**"; h=1 } printf "- [ ] **%s** · %s\n", RCAT[i], RT[i] } }
    print "" }

  if (hayQ) {
    print "## Estadísticas de la Mac"
    print "\n**Procesador**"
    printf "- %s · %s\n", QT["cpu","modelo"], QT["cpu","nucleos"]
    printf "- %s Uso de CPU: %s\n", semaforo(qn("cpu","uso_pct"),50,85), QT["cpu","uso_pct"]
    printf "- %s\n", QT["cpu","carga_1m"]
    print "\n**Memoria RAM**"
    rt=qn("ram","total_gb")
    printf "```\n"
    split("apps_gb cableada_gb comprimida_gb cache_gb libre_gb", rk, " "); split("Apps|Sistema|Comprimida|Caché archivos|Libre", rn, "|")
    for (i=1;i<=5;i++) printf "%s %s %5.1f GB  %3d%%\n", pad(rn[i],15), barra(qn("ram",rk[i]),rt,30), qn("ram",rk[i]), (rt>0?qn("ram",rk[i])*100/rt:0)
    printf "```\n"
    printf "- %s Memoria disponible: %d%% · presión %s\n", (pres==4 ? "🔴" : pres==2 ? "🟡" : "🟢"), qn("ram","libre_pct"), QT["ram","presion"]
    printf "- %s %s\n", semaforo(qn("ram","swap_gb"),2,8), QT["ram","swap_gb"]
    if (np) { print "\n**Apps que más consumen** (sumando todos sus procesos)"
      print "| App | RAM | CPU ahora | Energía | Procesos |"; print "|---|---:|---:|---:|---:|"
      for (i=1;i<=np && i<=10;i++) printf "| %s | %s | %.0f%% | %.0f | %d |\n", celda(PN[i]), (PR[i]>=1024?sprintf("%.1f GB",PR[i]/1024):PR[i] " MB"), PC[i], PW[i], PK[i] }
    print "\n**Temperaturas**"
    if (qn("temp","chip")>=0) printf "- %s %s\n", semaforo(qn("temp","chip_max"),85,100), QT["temp","chip"]
    if (qn("temp","gpu")>=0) printf "- %s %s\n", semaforo(qn("temp","gpu_max"),85,100), QT["temp","gpu"]
    if (qn("temp","ssd")>=0) printf "- %s %s\n", semaforo(qn("temp","ssd_max"),60,70), QT["temp","ssd"]
    if (qn("temp","bateria")>=0) printf "- %s %s\n", semaforo(qn("temp","bateria_max"),38,42), QT["temp","bateria"]
    printf "- %s Presión térmica: %s\n", semaforo(qn("temp","presion_termica"),1,2), QT["temp","presion_termica"]
    if (qn("bateria","salud_pct")>=0) { print "\n**Batería**"
      printf "- %s %s\n- %s %s\n- %s\n", semaforo_inv(qn("bateria","salud_pct"),85,80), QT["bateria","salud_pct"], semaforo(qn("bateria","ciclos"),800,1000), QT["bateria","ciclos"], QT["bateria","carga_pct"] }
    print "\n**Sistema**"
    printf "- %s Encendida sin reiniciar: %d días\n", semaforo(dias,7,14), dias
    printf "- %d procesos · %d apps abiertas · %d apps al iniciar sesión · %d servicios de terceros activos\n", qn("sistema","procesos"), qn("sistema","apps_abiertas"), nini, nact
    printf "- %s · %s\n", QT["sistema","bajo_consumo"], QT["sistema","spotlight"]
    printf "- %s Disco libre: %s (%d%%)%s\n", semaforo_inv(plibre_pct,20,10), hum(libre), plibre_pct+0.5, (ni ? " · se puede liberar " hum(seg) " sin riesgo" : "")
    printf "- Actualizaciones pendientes: %d (%d recomendadas, %d para revisar) · %d apps se actualizan solas\n\n", nu, uc["RECOMENDADA"], uc["REVISAR"], nsola
  }

  if (ni) { print "## Qué se puede limpiar"
  print "| Módulo | SEGURO | REVISAR | MANTENER | % del total limpiable |"
  print "|---|---:|---:|---:|---:|"
  for (i=1;i<=NO;i++){ m=ORD[i]; if (!n[m]) continue; r=tot[m,"SEGURO"]+tot[m,"REVISAR"]
    printf "| %s | %s | %s | %s | %s |\n", NOM[m], hum(tot[m,"SEGURO"]), hum(tot[m,"REVISAR"]), hum(tot[m,"MANTENER"]), pct(r,recup+gdec) }
  printf "| **Total** | **%s** | **%s** | %s | 100%% |\n\n", hum(seg), hum(rev+gdec), hum(man)
  print "```"
  for (i=1;i<=NO;i++){ m=ORD[i]; if (!n[m]) continue; r=tot[m,"SEGURO"]+tot[m,"REVISAR"]; if (r<=0) continue
    printf "%s %s %9s  %4s\n", pad(NOM[m],19), barra(r,maxr,30), hum(r), pct(r,recup+gdec) }
  print "```"
  print "█ = SEGURO + REVISAR"
  print "" }

  for (i=1;i<=NO;i++){ m=ORD[i]; if (!n[m]) continue
    printf "### %s · %s en %d elementos\n", NOM[m], hum(tt[m]), n[m]
    print "| Tamaño | Clase | Elemento | Motivo |"; print "|---:|---|---|---|"
    delete usado_i
    for (t=1;t<=5;t++){ b=0; bk=-1; for (j=1;j<=N[m];j++) if (!((m,j) in usado_i) && IK[m,j]>bk){bk=IK[m,j]; b=j}
      if (!b) break; usado_i[m,b]=1
      printf "| %s | %s | `%s` | %s |\n", hum(IK[m,b]), IC[m,b], celda(c(IP[m,b])), celda(IM[m,b]) }
    if (n[m]>5) printf "\n_…y %d más (resumen.sh --detalle %s)._\n", n[m]-5, m
    print ""
  }

  if (ng) { print "### Grupos de duplicados más grandes"
    print "| Se recupera | Copias | Conservar |"; print "|---:|---:|---|"
    delete usado_i
    for (t=1;t<=10;t++){ b=0; bk=-1; for (j=1;j<=ng;j++) if (!(j in usado_i) && GK[j]>bk){bk=GK[j]; b=j}
      if (!b) break; usado_i[b]=1; split(GL[b], g, "\t")
      printf "| %s | %d | `%s` |\n", hum(GK[b]), g[4], celda(c(g[5])) }
    print "" }

  print "## Seguridad"
  if (na) { print "| Nivel | Alerta |"; print "|---|---|"
    for (lv=1;lv<=3;lv++){ L=(lv==1)?"ALTA":(lv==2)?"MEDIA":"INFO"
      for (i=1;i<=na;i++){ split(A[i],a,"\t"); if (a[1]==L) printf "| %s | %s |\n", L, celda(a[2]) } }
  } else print "Sin alertas."
  print ""
  if (D["proteccion","sip"]!="") {
    printf "- SIP: %s · Gatekeeper: %s · FileVault: %s · Firewall: %s · XProtect: %s · Apps revisadas: %d\n", D["proteccion","sip"], D["proteccion","gatekeeper"], D["proteccion","filevault"], D["proteccion","firewall"], D["proteccion","xprotect"], napps
    printf "- Puertos escuchando: %s\n\n", D["proteccion","puertos_escuchando"]
  }
  if (nt) { print "### Apps con permisos sensibles"; print "| Permiso | App |"; print "|---|---|"
    for (i=1;i<=nt;i++){ split(T[i],a,"\t"); printf "| %s | `%s` |\n", a[1], a[2] } ; print "" }
  if (ns) { print "### Servicios en segundo plano de terceros"; print "| Dónde | Servicio | Programa | Firma | Estado |"; print "|---|---|---|---|---|"
    for (i=1;i<=ns;i++){ split(S[i],a,"\t"); printf "| %s | %s | `%s` | %s | %s |\n", a[1], celda(a[2]), celda(c(a[3])), celda(a[4]), a[5] } ; print "" }
  if (ne) { print "### Extensiones de navegador"; print "| Navegador | Extensión | Versión |"; print "|---|---|---|"
    for (i=1;i<=ne;i++){ split(E[i],a,"\t"); printf "| %s | %s | %s |\n", a[1], celda(a[2]=="—"||a[2]==""?a[4]:a[2]), a[3] } ; print "" }
  if (nr) { print "### Procesos con conexiones de red (tuyos)"; print "| Proceso | Escucha en puertos | Conexiones abiertas |"; print "|---|---|---:|"
    for (i=1;i<=nr;i++){ split(R[i],a,"\t"); printf "| %s | %s | %s |\n", a[1], a[2], a[3] } ; print "" }

  if (!hayQ && (ntc || D["rendimiento","memoria_libre"]!="")) { print "## Rendimiento"
    printf "- Carga: %s · Memoria libre: %s · Comprimida: %s MB\n- Swap: %s\n", D["rendimiento","carga"], D["rendimiento","memoria_libre"], D["rendimiento","comprimida_mb"], D["rendimiento","swap"]
    print "\n| Más CPU | Más RAM |"; print "|---|---|"
    for (i=1;i<=(ntc>ntr?ntc:ntr);i++) printf "| %s | %s |\n", TC[i], TR[i]
    print "" }

  if (nu) { print "## Actualizaciones pendientes"
    print "| App | Origen | Versión | Clase |"; print "|---|---|---|---|"
    for (i=1;i<=nu;i++) printf "| %s | %s | %s → **%s** | %s |\n", celda(UN[i]), UF[i], UA[i], UV[i], UC[i]
    print "\n_Para elegir cuáles instalar: actualizar.sh --lista (con los ID) · el usuario decide una por una._\n" }

  print "## Salud y otros datos"
  for (i=1;i<=nd;i++){ split(DD[i],a,"\t"); printf "- %s · %s: %s\n", a[1], a[2], a[3] }
  print ""

  if (nm) { print "## Mapa del disco (carpetas que más ocupan)"; print "```"
    delete usado_i; maxm=0; for (j=1;j<=nm;j++) if (MK[j]>maxm) maxm=MK[j]
    for (t=1;t<=15;t++){ b=0; bk=-1; for (j=1;j<=nm;j++) if (!(j in usado_i) && MK[j]>bk){bk=MK[j]; b=j}
      if (!b) break; usado_i[b]=1; s=c(MP[b]); if (length(s)>38) s="…" substr(s, length(s)-36)
      printf "%-38s %s %9s\n", s, barra(MK[b],maxm,24), hum(MK[b]) }
    print "```"; print "" }

  if (nx) { print "## No se pudo revisar"; for (i=1;i<=nx;i++){ split(X[i],a,"\t"); printf "- **%s** · `%s`: %s\n", a[1], c(a[2]), a[3] } ; print "" }

  if (ANT!="/dev/null") {
    print "## Comparación con el escaneo anterior (" pfecha ")"
    if (plibre!="") printf "Espacio libre: %s → %s (%s)\n\n", hum(plibre), hum(libre), (libre>=plibre?"+":"") hum(libre-plibre)
    print "| Módulo | Antes | Ahora | Cambio |"; print "|---|---:|---:|---:|"
    for (i=1;i<=NO;i++){ m=ORD[i]; if (!(m in tt) || !(m in pt)) continue
      printf "| %s | %s | %s | %s%s |\n", NOM[m], hum(pt[m]), hum(tt[m]), (tt[m]>=pt[m]?"+":""), hum(tt[m]-pt[m]) }
    k=0; for (j=1;j<=nm;j++) if ((MP[j] in pm) && MK[j]-pm[MP[j]]>=102400) { k++; CP[k]=MP[j]; CK[k]=MK[j]-pm[MP[j]] }
    if (k) { print "\n**Carpetas que más crecieron:**"
      delete usado_i; for (t=1;t<=8;t++){ b=0; bk=-1; for (j=1;j<=k;j++) if (!(j in usado_i) && CK[j]>bk){bk=CK[j]; b=j}
        if (!b) break; usado_i[b]=1; printf "- `%s`: +%s\n", c(CP[b]), hum(CK[b]) } }
    print ""
  }
  print "_Archivo del escaneo: " c(ARCH) "_"
}
function pseg_rev_total(  m,s){ for (m in prec) s+=prec[m]; return s }
' "$ARCH"
