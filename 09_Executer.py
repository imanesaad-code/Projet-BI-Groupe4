"""Lanceur WAN V2. Sans --executer, vérifications uniquement."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import uuid
import pyodbc

NOMS = ['01_Extraction_OLTP','02_Staging_Nettoyage_CSV','03_Chargement_DW']
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--racine',type=Path,default=Path(r'D:\WAN_V2'))
    p.add_argument('--dtexec',help='Chemin de DTExec.exe 64 bits')
    p.add_argument('--executer',action='store_true',help='Recharger les tables de TP')
    p.add_argument('--manuel',action='store_true',help='Suivre les lancements dans Visual Studio')
    a=p.parse_args()
    racine=a.racine.resolve()
    packages=[racine/'PROJET-BI04'/(n+'.dtsx') for n in NOMS]
    for f in packages+[racine/'03_Sources_CSV'/'releves_prestataire_liaisons.csv']:
        if not f.is_file():
            raise FileNotFoundError(f)
    exe=a.dtexec or shutil.which('DTExec.exe')
    if not exe:
        for v in ('170','160'):
            path=Path(os.environ.get('ProgramFiles',r'C:\Program Files'))/'Microsoft SQL Server'/v/'DTS'/'Binn'/'DTExec.exe'
            if path.is_file():
                exe=str(path)
                break
    if not a.manuel and not (exe and Path(exe).is_file()):
        raise SystemExit("DTExec introuvable. Utiliser --dtexec CHEMIN ou --manuel.")
    if racine!=Path(r'D:\WAN_V2'):
        print('Vérifier le chemin absolu du CSV dans SSIS. Les bases doivent être sur localhost.')
    cn=pyodbc.connect('DRIVER={ODBC Driver 18 for SQL Server};SERVER=localhost;DATABASE=WAN_ODS;Trusted_Connection=yes;TrustServerCertificate=yes;',autocommit=True)
    try:
        c=cn.cursor()
        c.execute("""IF DB_ID('WAN_DW') IS NULL OR DB_ID('WAN_OLTP') IS NULL
          OR OBJECT_ID('dbo.usp_WAN_Debut','P') IS NULL OR OBJECT_ID('dbo.usp_WAN_Fin','P') IS NULL
          OR OBJECT_ID('dbo.usp_WAN_Echec','P') IS NULL OR OBJECT_ID('dbo.usp_Charger_Releves_Prestataire','P') IS NULL
          THROW 51101,'Bases ou procedures absentes. Verifier V2 et script 08.',1;""")
        print('Bases et procédures détectées. Mode :', 'Visual Studio' if a.manuel else exe)
        if not a.executer:
            print('Précontrôle seul. Aucun package lancé.')
            return
        lock=c.execute("""SET NOCOUNT ON; DECLARE @r int;
         EXEC @r=sys.sp_getapplock @Resource='WAN_V2_Lot',@LockMode='Exclusive',@LockOwner='Session',@LockTimeout=0;
         SELECT @r;""").fetchval()
        if lock<0:
            raise RuntimeError('Lot en cours ou verrou indisponible.')
        lot=str(uuid.uuid4())
        dossier=racine/'Journaux'/lot
        dossier.mkdir(parents=True)
        print('Lot',lot)
        for nom,f in zip(NOMS,packages):
            if a.manuel:
                input('Préparer '+nom+' dans Visual Studio. Entrée AVANT de le lancer : ')
            ident=c.execute("EXEC dbo.usp_WAN_Debut ?,?",lot,nom).fetchval()
            print(nom,'IDExecution',ident,flush=True)
            try:
                if a.manuel:
                    rep=input('Exécuter maintenant ce package. Après fin verte saisir OK, sinon saisir le message d’erreur : ')
                    if rep.strip().upper()!='OK':
                        raise RuntimeError(rep or 'Arrêt manuel')
                else:
                    journal=dossier/(nom+'.log')
                    with journal.open('wb') as out:
                        rc=subprocess.run([exe,'/FILE',str(f),'/REPORTING','V'],cwd=racine,stdout=out,stderr=subprocess.STDOUT).returncode
                    if rc:
                        raise RuntimeError(f'DTExec code {rc}. Voir {journal}')
                c.execute('EXEC dbo.usp_WAN_Fin ?',ident)
                print(tuple(c.execute('SELECT StatutExecution,LignesLues,LignesChargees,NbDoublons FROM dbo.etl_Journal_Execution WHERE IDExecution=?',ident).fetchone()))
            except BaseException as err:
                c.execute("EXEC dbo.usp_WAN_Echec ?,?",ident,(str(err) or type(err).__name__)[:300])
                raise
    finally:
        cn.close()
if __name__=='__main__':
    main()
