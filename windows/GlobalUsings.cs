// WPF projects leave System.IO out of the implicit usings (to avoid a clash with
// System.Windows.Shapes.Path), so add it back for File, Path, Directory, streams, etc.
global using System.IO;
