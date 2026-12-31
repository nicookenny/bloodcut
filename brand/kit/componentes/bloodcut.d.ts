import * as React from "react";

/** Marca de BloodCut: cuatro escuadras de corte alrededor de un cuadro rojo. */
export interface LogoProps { variant?: "horizontal" | "mark"; height?: number; small?: boolean; on?: "crimson" }
export declare const Logo: React.FC<LogoProps>;

/** Los 25 íconos del producto, en trazo de 1,3 sobre una grilla de 16. */
export interface IconProps { name: "media" | "audio" | "texto" | "subtitulos" | "efectos" | "seleccionar" | "cuchilla" | "dividir" | "eliminar" | "iman" | "deshacer" | "rehacer" | "reproducir" | "pausar" | "corte-anterior" | "corte-siguiente" | "ver" | "ocultar" | "sonido" | "silencio" | "fotograma" | "transicion" | "cortina" | "agregar" | "quitar"; size?: number; filled?: boolean; label?: string }
export declare const Icon: React.FC<IconProps> & { names: string[] };

/** Botón de texto, en tres pesos. */
export interface ButtonProps { variant?: "primary" | "secondary" | "quiet"; size?: "large"; block?: boolean; icon?: string; goes?: boolean; href?: string; pressed?: boolean; disabled?: boolean; onClick?: () => void; children: React.ReactNode }
export declare const Button: React.FC<ButtonProps>;

/** Herramienta de la línea de tiempo o de la barra superior. */
export interface IconButtonProps { icon: string; label: string; pressed?: boolean; disabled?: boolean; onClick?: () => void }
export declare const IconButton: React.FC<IconButtonProps>;

/** Pestañas de texto: la actual va en ink, el resto en ink-3. */
export interface TextTabsProps { label: string; options: { id: string; label: string; icon?: string }[]; value?: string; defaultValue?: string; size?: "workspace"; icons?: boolean; onChange?: (id: string) => void }
export declare const TextTabs: React.FC<TextTabsProps>;

/** Campo de texto o de opciones, con la etiqueta a la izquierda. */
export interface FieldProps { label: string; hideLabel?: boolean; value?: string; defaultValue?: string; options?: { id: string; label: string }[]; placeholder?: string; disabled?: boolean; onChange?: (value: string) => void }
export declare const Field: React.FC<FieldProps>;

/** Un ajuste: nombre, recorrido y valor en la misma fila. */
export interface SliderRowProps { label: string; min?: number; max?: number; step?: number; origin?: number; value?: number; defaultValue?: number; decimals?: number; unit?: string; format?: (value: number) => string; disabled?: boolean; onChange?: (value: number) => void }
export declare const SliderRow: React.FC<SliderRowProps>;

/** Avance de algo que tarda, con su nombre y el porcentaje. */
export interface ProgressBarProps { label: string; value: number }
export declare const ProgressBar: React.FC<ProgressBarProps>;

/** Opción grande con la forma del cuadro que produce. */
export interface OptionCardProps { title: string; detail: string; ratio?: number; selected?: boolean; disabled?: boolean; onClick?: () => void }
export declare const OptionCard: React.FC<OptionCardProps>;

/** Escuadras blancas que encuadran la imagen seleccionada. */
export interface CropMarksProps { size?: number; weight?: number; children: React.ReactNode }
export declare const CropMarks: React.FC<CropMarksProps>;

/** Un clip de la biblioteca, con sus tres estados. */
export interface MediaTileProps { name: string; src: string; duration?: string; status?: "ready" | "loading" | "offline"; progress?: number; onAdd?: () => void; onReconnect?: () => void }
export declare const MediaTile: React.FC<MediaTileProps>;

/** Un bloque de la línea de tiempo: video, texto o audio. */
export interface ClipProps { kind?: "video" | "title" | "audio"; name: string; duration: string; src?: string; levels?: number[]; selected?: boolean; onClick?: () => void }
export declare const Clip: React.FC<ClipProps>;

/** Tiempo, reproducción y un control a la derecha. */
export interface TransportProps { time: string; total: string; playing?: boolean; onToggle?: (playing: boolean) => void; onPrevious?: () => void; onNext?: () => void; children?: React.ReactNode }
export declare const Transport: React.FC<TransportProps>;

/** La cadena de corrección, en el orden en que se aplica. */
export interface NodeChainProps { nodes: { id: string; label: string; changed?: boolean; off?: boolean }[]; value?: string; defaultValue?: string; onChange?: (id: string) => void }
export declare const NodeChain: React.FC<NodeChainProps>;

/** Rueda para empujar un rango de tonos hacia un color. */
export interface ColorWheelProps { label: string; value?: { x: number; y: number }; defaultValue?: { x: number; y: number }; onChange?: (value: { x: number; y: number }) => void }
export declare const ColorWheel: React.FC<ColorWheelProps>;

/** Volumen de una pista, con su medidor al lado. */
export interface FaderProps { label: string; value?: number; defaultValue?: number; level?: number; onChange?: (db: number) => void }
export declare const Fader: React.FC<FaderProps>;

